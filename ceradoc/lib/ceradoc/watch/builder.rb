# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'

module Ceradoc
  module Watch
    # One pass of the watch: the {SourceGraph} over the watched set, the
    # plan, the conversions, the outputs, the lint findings and the
    # format check.
    #
    # A pass is driven by the changed set the {Poller} observed. The
    # pass adds the changed paths to the twin, asks
    # {Ceradoc::Incremental.plan} for the minimal reparse set — the
    # changed files plus their transitive includers — and converts
    # exactly that set through the CLI's own `convert` code path
    # (`parse_file`, optional include resolution, `serialize`). A file
    # that fails becomes a {Failure} on the result, never an exception
    # out of the pass. After the conversions the twin re-materializes
    # the changed files, so the include edges the next plan closes over
    # describe the files as they are now.
    #
    # The twin lives for the session only: a private sidecar that is
    # never persisted to the user's cache, warmed from nothing — a watch
    # start is a cold build, and every later pass is incremental over
    # the edges this session recorded.
    class Builder
      # @return [Options]
      attr_reader :options
      # @return [Ceradoc::SourceGraph::Graph]
      attr_reader :graph
      # @return [String] the directory output paths mirror (the watched set's root)
      attr_reader :root

      # @param options [Options]
      # @param root [String] watched-set root output paths are relative to
      # @param context [Ceradoc::Context]
      # @param clock [#call] monotonic clock for the pass duration
      def initialize(options, root: Dir.pwd, context: Ceradoc.context,
                     clock: Watch.method(:clock))
        @options = options
        @root = File.expand_path(root)
        @context = context
        @clock = clock
        @graph = SourceGraph::Graph.new(sidecar: session_sidecar, context: context)
      end

      # Rebuild +changed+ and their transitive includers.
      #
      # @param changed [String, Array<String>] paths edited since the
      #   last pass (or every watched path, for a cold pass)
      # @return [Result] what the pass rebuilt, wrote, found and skipped
      def build(changed)
        started = @clock.call
        changed = Array(changed).map { |path| File.expand_path(path) }.uniq.sort
        changed.each { |path| graph.node(path) }
        plan = Incremental.plan(graph, changed: changed)

        rebuilt = []
        outputs = []
        failures = []
        removed = []
        plan[:reparse].each do |path|
          if File.exist?(path)
            rebuild(path, rebuilt, outputs)
          else
            removed << path
          end
        rescue StandardError => e
          failures << Failure.new(path: path, message: "#{e.class}: #{e.message}")
        end

        refresh(changed)
        diagnostics = options.lint ? lint(rebuilt) : []
        unformatted = options.fmt_check ? format_check(rebuilt, failures) : []

        Result.new(changed: changed, reparse: plan[:reparse], rebuilt: rebuilt,
                   outputs: outputs, removed: removed, failures: failures,
                   diagnostics: diagnostics, unformatted: unformatted,
                   reused: plan[:reuse], duration: @clock.call - started).freeze
      end

      private

      # Convert +path+ through the CLI `convert` path and write its
      # output, when an output directory was given. A failure raises to
      # {#build}, which records it.
      def rebuild(path, rebuilt, outputs)
        source_format = options.from || @context.detect_format(path)
        raise Ceradoc::UnsupportedFormatError.new(path, available: @context.registered_formats) unless source_format

        document = @context.parse_file(path, format: source_format)
        document = resolve_includes(document, path) if options.resolve_includes
        output = @context.serialize(document, to: options.to, **options.convert_options)
        outputs << Output.new(source: path, path: write(path, output)) if options.output_dir
        rebuilt << path
      end

      def resolve_includes(document, path)
        @context.resolve_includes(
          document,
          base_dir: options.base_dir || File.dirname(path),
          missing_include: options.missing_include,
          source_path: path
        )
      end

      # Write +output+ at the source's path mirrored under --output-dir:
      # relative to the watched set's root, target extension swapped in.
      def write(path, output)
        target = output_path_for(path)
        FileUtils.mkdir_p(File.dirname(target))
        File.write(target, output)
        target
      end

      def output_path_for(path)
        relative = relative_path(path)
        File.join(options.output_dir,
                  "#{relative.delete_suffix(File.extname(relative))}#{target_extension}")
      end

      # The source's path under the watched set's root; a file outside
      # the root (an included fragment beyond the globs) writes under its
      # own name.
      def relative_path(path)
        prefix = "#{root}/"
        path.start_with?(prefix) ? path.delete_prefix(prefix) : File.basename(path)
      end

      def target_extension
        @target_extension ||=
          @context.registry.options_for(options.to)&.fetch(:extensions)&.first || ".#{options.to}"
      end

      # Re-materialize the changed files in the twin so the include edges
      # the next plan closes over describe their current content. A file
      # that does not parse keeps the edges of its last good parse; the
      # conversion step already recorded its failure.
      def refresh(paths)
        paths.each do |path|
          next unless File.exist?(path)

          node = graph.node(path)
          node.demote
          graph.materialize(node)
        rescue StandardError
          nil
        end
      end

      # Lint the rebuilt files with the rules of their formats.
      def lint(paths)
        return [] if paths.empty?

        Ceradoc::Lint.run(paths, format: options.from)
      end

      # Name the rebuilt files that are not canonically formatted,
      # never rewriting them: the rule `ceradoc fmt --check` applies. A
      # format with no formatter is a failure, as it is in `fmt`.
      def format_check(paths, failures)
        paths.reject do |path|
          text = File.read(path)
          source_format = options.from || @context.detect_format(path)
          Ceradoc::Formatter.format(text, format: source_format) == text
        rescue StandardError => e
          failures << Failure.new(path: path, message: "#{e.class}: #{e.message}")
          true
        end
      end

      # A session-private sidecar path that is never written: the twin
      # starts cold and its edges stay with the session.
      def session_sidecar
        SourceGraph::Sidecar.new(File.join(Dir.tmpdir, "ceradoc-watch-#{Process.pid}"))
      end
    end
  end
end
