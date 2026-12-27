# frozen_string_literal: true

module Ceradoc
  module Watch
    # Change detection, stdlib only: an mtime sweep over the watched
    # paths diffed against the last snapshot, and the debounce that
    # turns a burst of saves into one change set.
    #
    # The watched set is the globs' current matches plus any path added
    # by {#watch} — the include targets the twin discovers, so editing a
    # fragment the globs do not match still rebuilds the documents that
    # include it. A file's signature is its mtime (float, so a
    # sub-second save is visible) and size; a missing file signs as nil,
    # so deletions and re-creations are changes too.
    #
    # Time is injected: `sleeper` waits and `clock` reads now. A spec
    # passes a sleeper that advances a fake clock and performs scripted
    # edits, driving whole passes without sleeping.
    class Poller
      # @return [Array<String>] the globs
      attr_reader :globs
      # @return [Float] seconds between sweeps
      attr_reader :interval
      # @return [Float] quiet window that ends a burst of saves
      attr_reader :debounce
      # @return [#call] sleeper: receives the seconds to wait
      attr_reader :sleeper
      # @return [#call] clock: returns monotonic seconds
      attr_reader :clock

      # @param globs [String, Array<String>] watched globs
      # @param interval [Float] seconds between sweeps
      # @param debounce [Float] quiet window that ends a burst of saves
      # @param sleeper [#call] receives the seconds to wait
      # @param clock [#call] returns monotonic seconds
      def initialize(globs, interval:, debounce:,
                     sleeper: Watch.method(:sleep_for),
                     clock: Watch.method(:clock))
        @globs = Array(globs).map(&:to_s).freeze
        @interval = interval
        @debounce = debounce
        @sleeper = sleeper
        @clock = clock
        @extra = {}
        @baseline = {}
      end

      # The watched paths: the globs' current matches plus the paths
      # added by {#watch}, absolute and sorted.
      #
      # @return [Array<String>]
      def paths
        (matched + @extra.keys).uniq.sort
      end

      # Register +paths+ as watched and seed their baseline signatures,
      # so joining the watch set is not itself a change.
      #
      # @param paths [Array<String>]
      # @return [self]
      def watch(paths)
        Array(paths).each do |path|
          key = File.expand_path(path)
          @extra[key] = true
          @baseline[key] = signature(key)
        end
        self
      end

      # Take the current state as the baseline.
      #
      # @return [self]
      def baseline!
        @baseline = sweep
        self
      end

      # The paths whose signature differs from the baseline — edited,
      # created, deleted or re-created. Pure: the baseline does not
      # move, so the same disk state yields the same answer.
      #
      # @return [Array<String>] sorted absolute paths
      def changes
        diff(@baseline, sweep)
      end

      # Wait one interval, then return the settled change set: empty
      # when nothing changed, otherwise the debounced set {#settle}
      # moves into the baseline.
      #
      # @return [Array<String>]
      def wait
        sleeper.call(interval)
        changed = changes
        changed.empty? ? [] : settle(changed)
      end

      # End a burst of saves: keep sweeping until a full +debounce+
      # window passes with no further write, then move the baseline to
      # the settled state and return the union of everything the burst
      # touched.
      #
      # @param changes [Array<String>] the changes that opened the burst
      # @return [Array<String>] sorted absolute paths
      def settle(changes)
        settled = changes.dup
        last = sweep
        deadline = clock.call + debounce
        loop do
          remaining = deadline - clock.call
          sleeper.call(remaining) if remaining.positive?
          current = sweep
          fresh = diff(last, current)
          break if fresh.empty?

          settled = (settled + fresh).uniq.sort
          last = current
          deadline = clock.call + debounce
        end
        @baseline = last
        settled
      end

      private

      def matched
        @globs.flat_map { |glob| Dir.glob(glob, sort: true) }
              .select { |path| File.file?(path) }
              .map { |path| File.expand_path(path) }
              .uniq
      end

      # Every watched path's signature; a missing file maps to nil.
      def sweep
        paths.to_h { |path| [path, signature(path)] }
      end

      def signature(path)
        stat = File.stat(path)
        [stat.mtime.to_f, stat.size]
      rescue SystemCallError
        nil
      end

      # Paths whose signature differs between two snapshots, sorted.
      def diff(before, after)
        (before.keys | after.keys)
          .reject { |path| before[path] == after[path] }
          .sort
      end
    end
  end
end
