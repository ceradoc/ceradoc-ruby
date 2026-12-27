# frozen_string_literal: true

require 'thor'

module Ceradoc
  module Watch
    # The `ceradoc watch` command (#716) as a registered Thor::Group, so
    # the CLI class declares it in one line — its Metrics/ClassLength
    # budget is full, the same reason `ceradoc lsp` is a group (#713).
    #
    # The group's single task turns the options into {Options} and runs
    # either one cold pass (`--once`: a CI or pre-commit gate whose exit
    # status honours `--fail-on`) or the watch loop until Ctrl-C, which
    # exits 0. Every pass prints one line per rebuilt file, its lint
    # diagnostics under `--lint`, the non-canonical files under
    # `--fmt-check`, and a summary.
    class Command < Thor::Group
      desc <<~DESC
        Watch the files GLOB... matches and rebuild, on each save, only what
        the save invalidated: the edited files plus every document that
        includes them, transitively — the reparse set
        Ceradoc::Incremental.plan computes over the SourceGraph include
        graph. Changes are detected by polling mtimes (stdlib only, no
        filesystem events); a burst of saves is debounced into one pass.

        Each pass converts the reparse set with the `convert` code path,
        writes the outputs under --output-dir at each source's path
        relative to the watched set's root with the target extension, and
        prints one line per rebuilt file — plus its lint diagnostics with
        --lint. --fmt-check names rebuilt files that are not canonically
        formatted, never rewriting them.

        --once runs a single cold pass over everything the globs match and
        exits: a CI or pre-commit gate whose exit status honours --fail-on.
        Ctrl-C exits 0.
      DESC

      argument :globs, type: :array, default: [], desc: 'Files to watch (globs)'

      class_option :to, aliases: '-t', desc: 'Target format (required)', type: :string
      class_option :from, aliases: '-f', desc: 'Source format (auto-detected from each extension)',
                          type: :string
      class_option :output_dir, desc: 'Directory outputs are written to (default: outputs are not written)',
                                type: :string
      class_option :lint, desc: 'Lint each rebuilt file and print its diagnostics',
                          type: :boolean, default: false
      class_option :fmt_check, desc: 'Report rebuilt files that are not canonically formatted (never rewrites)',
                               type: :boolean, default: false
      class_option :interval, desc: 'Seconds between mtime sweeps', type: :numeric,
                              default: Options::DEFAULT_INTERVAL
      class_option :debounce, desc: 'Quiet window, in seconds, that ends a burst of saves',
                              type: :numeric, default: Options::DEFAULT_DEBOUNCE
      class_option :once, desc: 'Run a single pass and exit (CI / pre-commit)',
                          type: :boolean, default: false
      class_option :fail_on, desc: 'Lowest severity that fails --once: error, warning, info, hint, any',
                             type: :string, default: Options::DEFAULT_FAIL_ON
      class_option :resolve_includes, desc: 'Resolve include:: directives inline (default: on)',
                                      type: :boolean, default: true
      class_option :missing_include, desc: 'Policy for missing includes: error, warn, silent, passthrough',
                                     type: :string, default: 'error'
      class_option :verbose, desc: 'Enable verbose output', type: :boolean, default: false

      def self.banner = 'ceradoc watch GLOB... [OPTIONS]'

      def watch
        # A piped watch must stream its rebuilt lines, not sit in the
        # block buffer until it exits.
        $stdout.sync = true
        watch_options = build_options
        if options[:once]
          run_once(watch_options)
        else
          run_loop(watch_options)
        end
      rescue Ceradoc::Error, ArgumentError => e
        error "Error: #{e.message}"
        exit 1
      rescue StandardError => e
        error "Error: #{e.message}"
        warn "[verbose] #{e.backtrace.join("\n")}" if options[:verbose]
        exit 1
      end

      private

      def build_options
        if globs.empty?
          error 'Error: at least one GLOB is required.'
          exit 1
        end
        unless options[:to]
          error 'Error: --to is required.'
          exit 1
        end

        Options.new(
          to: options[:to],
          from: options[:from],
          output_dir: options[:output_dir],
          interval: option_or(:interval, Options::DEFAULT_INTERVAL),
          debounce: option_or(:debounce, Options::DEFAULT_DEBOUNCE),
          fail_on: option_or(:fail_on, Options::DEFAULT_FAIL_ON),
          lint: options[:lint],
          fmt_check: options[:fmt_check],
          resolve_includes: option_or(:resolve_includes, true),
          missing_include: option_or(:missing_include, 'error')
        )
      end

      # An option's value, or +default+ when it was never set (a direct
      # instance call skips Thor's option defaults).
      def option_or(key, default)
        value = options[key]
        value.nil? ? default : value
      end

      # --once: one cold pass, report it, exit non-zero when the pass
      # failed under --fail-on, or when the globs matched nothing.
      def run_once(watch_options)
        result = Session.new(globs, options: watch_options).run_once
        report(result)
        if result.changed.empty?
          error "Error: no documents match: #{globs.join(' ')}"
          exit 1
        end

        exit 1 if result.failed?(watch_options.fail_on)
      end

      # The watch loop: the trap only flips a flag the loop checks between
      # passes, so an interrupt leaves no half-written state and exits 0.
      def run_loop(watch_options)
        session = Session.new(globs, options: watch_options)
        error "Warning: no documents match #{globs.join(' ')} yet; watching." if session.poller.paths.empty?
        previous = nil
        interrupted = false
        previous = trap('INT') { interrupted = true }
        session.run(stop: -> { interrupted }) { |result| report(result) }
        warn 'Ceradoc watch stopped.'
      ensure
        trap('INT', previous) if previous.is_a?(Proc) || previous.is_a?(String)
      end

      def report(result)
        result.rebuilt.each do |source|
          output = result.output_for(source)
          puts(output ? "rebuilt #{display_path(source)} -> #{display_path(output.path)}" : "rebuilt #{display_path(source)}")
        end
        result.removed.each { |path| puts "removed #{display_path(path)}" }
        unless result.diagnostics.empty?
          text = Ceradoc::Lint::Channel::Terminal.new.emit(result.diagnostics)
          puts text unless text.empty?
        end
        result.unformatted.each { |path| error "✗ #{display_path(path)} is not canonically formatted" }
        result.failures.each { |failure| error "failed: #{display_path(failure.path)}: #{failure.message}" }
        puts "#{result.rebuilt.size} rebuilt, #{result.reused.size} reused (#{result.duration.round(2)}s)"
      end

      # A path as the user typed it: relative to the working directory
      # when it is inside it.
      def display_path(path)
        prefix = "#{Dir.pwd}/"
        path.start_with?(prefix) ? path.delete_prefix(prefix) : path
      end

      def error(message) = warn(message)
    end
  end
end
