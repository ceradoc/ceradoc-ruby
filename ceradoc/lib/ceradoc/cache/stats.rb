# frozen_string_literal: true

module Ceradoc
  class Cache
    # The counters of a cache instance (#763): hits, misses and the
    # entry count on disk. A frozen value object.
    class Stats
      # @return [Integer] lookups served from the cache
      attr_reader :hits
      # @return [Integer] lookups that missed
      attr_reader :misses
      # @return [Integer] entries currently on disk
      attr_reader :size

      # @param hits [Integer]
      # @param misses [Integer]
      # @param size [Integer]
      def initialize(hits: 0, misses: 0, size: 0)
        @hits = hits
        @misses = misses
        @size = size
        freeze
      end

      # @return [String] the one-line form the CLI prints under --stats
      def to_s
        "hits=#{hits} misses=#{misses} size=#{size}"
      end
    end
  end
end
