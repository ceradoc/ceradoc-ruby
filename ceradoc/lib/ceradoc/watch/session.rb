# frozen_string_literal: true

module Ceradoc
  module Watch
    # The watch loop: one cold pass over everything the globs match,
    # then a pass per settled burst of changes. Each pass rebuilds the
    # changed files and their transitive includers; the include targets
    # the twin discovers join the polled set, so a fragment outside the
    # globs still triggers its includers.
    #
    # Nothing here sleeps on its own: the {Poller}'s injected `sleeper`
    # and `clock` own time, so a spec drives whole passes — with edits
    # scripted between them — without waiting.
    class Session
      # @return [Options]
      attr_reader :options
      # @return [Poller]
      attr_reader :poller
      # @return [Builder]
      attr_reader :builder

      # @param globs [String, Array<String>] the watched globs
      # @param options [Options, nil] a prepared Options; when nil the
      #   remaining keywords build one
      # @param context [Ceradoc::Context]
      # @param sleeper [#call] receives the seconds to wait
      # @param clock [#call] returns monotonic seconds
      # @param keywords [Hash] {Options} keywords when `options:` is nil
      def initialize(globs, options: nil, context: Ceradoc.context,
                     sleeper: Watch.method(:sleep_for),
                     clock: Watch.method(:clock), **keywords)
        @context = context
        @options = options || Options.new(context: context, **keywords)
        @poller = Poller.new(globs, interval: @options.interval,
                                    debounce: @options.debounce,
                                    sleeper: sleeper, clock: clock)
        poller.baseline!
        @builder = Builder.new(@options, root: self.class.root_for(poller.paths),
                                         context: context, clock: clock)
      end

      # One pass over everything the globs match: the `--once` spelling,
      # a cold build that needs no prior state.
      #
      # @return [Result]
      def run_once
        builder.build(poller.paths)
      end

      # Run the cold pass, then one pass per settled burst of changes
      # until +passes+ incremental passes have run or +stop+ returns
      # true.
      #
      # @param passes [Integer, nil] maximum incremental passes (nil
      #   runs until stopped)
      # @param stop [#call, nil] returns true to stop between passes
      # @yield [Result] each pass's result, as it completes
      # @return [Array<Result>] every pass, the cold build first
      def run(passes: nil, stop: nil, &listener)
        results = [announce(build_and_watch(poller.paths), &listener)]
        loop do
          break if passes && results.size > passes
          break if stop&.call

          changed = poller.wait
          next if changed.empty?

          results << announce(build_and_watch(changed), &listener)
        end
        results
      end

      # The watched set's common ancestor directory: output paths
      # mirror each source relative to it. Falls back to the working
      # directory when the globs match nothing yet.
      #
      # @param paths [Array<String>]
      # @return [String]
      def self.root_for(paths)
        return Dir.pwd if paths.empty?

        segments = paths.map { |path| File.dirname(File.expand_path(path)).split(File::SEPARATOR) }
        root = segments.first
        segments.drop(1).each do |candidate|
          root = root.take_while.with_index { |segment, index| segment == candidate[index] }
        end
        File.join(root)
      end

      private

      # Build one pass, then add the include targets the twin discovered
      # to the polled set.
      def build_and_watch(changed)
        result = builder.build(changed)
        poller.watch(builder.graph.nodes.map(&:path))
        result
      end

      def announce(result, &listener)
        listener&.call(result)
        result
      end
    end
  end
end
