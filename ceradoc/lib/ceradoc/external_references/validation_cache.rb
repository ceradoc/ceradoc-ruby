# frozen_string_literal: true

module Ceradoc
  module ExternalReferences
    # Per-Ractor metadata-only validation cache.
    #
    # Entries are keyed by resolved path, file stat (size and mtime),
    # validator identity and registry key. Values hold only the
    # diagnostics produced by the validator, never asset bytes. The
    # cache is stored in {RactorSupport} so each Ractor (and therefore
    # each thread running in a Ractor) owns an isolated cache that can
    # be cleared independently; a Mutex protects concurrent threads
    # within one Ractor.
    class ValidationCache
      MAX_ENTRIES = 1024

      def initialize
        @entries = {}
        @mutex = Mutex.new
      end

      def fetch(key)
        @mutex.synchronize { @entries[key] }
      end

      def store(key, value)
        @mutex.synchronize do
          @entries.shift if !@entries.key?(key) && @entries.size >= MAX_ENTRIES
          @entries[key] = value
        end
        value
      end

      def clear!
        @mutex.synchronize { @entries.clear }
        self
      end

      def size
        @mutex.synchronize { @entries.size }
      end

      def empty?
        @mutex.synchronize { @entries.empty? }
      end
    end
  end
end
