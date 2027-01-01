# frozen_string_literal: true

require 'digest'

module Ceradoc
  # Content-addressed parse-result cache with timing and hit/miss stats
  # (#840). Keys are derived from SHA-256 hashes of the parse request
  # (+format+, source +text+ and options), so storing the same content
  # under different paths reuses the parsed CoreModel. The cache is
  # per-Ractor (callers create their own instance) and Hash-compatible
  # with the +parse_cache:+ contract of +resolve_includes+ and
  # +parse_included_with_core+.
  #
  # @example
  #   cache = Ceradoc::ParseCache.new
  #   cache.parse("# Title\n", format: :markdown)
  #   cache.parse("# Title\n", format: :markdown)
  #   cache.stats.to_s # => "hits=1 misses=1 size=1 parse_seconds=0.0123"
  class ParseCache
    # Counters and accumulated parse timing for a ParseCache.
    class Stats
      attr_reader :hits, :misses, :size, :parse_seconds

      def initialize(hits: 0, misses: 0, size: 0, parse_seconds: 0.0)
        @hits = hits
        @misses = misses
        @size = size
        @parse_seconds = parse_seconds.to_f
        freeze
      end

      def to_s
        seconds = format('%<seconds>.4f', seconds: parse_seconds)
        "hits=#{hits} misses=#{misses} size=#{size} parse_seconds=#{seconds}"
      end
    end

    MISS = Object.new.freeze
    private_constant :MISS

    def initialize
      @entries = {}
      @hits = 0
      @misses = 0
      @parse_seconds = 0.0
      @lock = Mutex.new
    end

    # Hash-compatible read. Increments hits/misses.
    def [](key)
      cached = @lock.synchronize do
        digest = digest_for(key)
        if @entries.key?(digest)
          @hits += 1
          @entries[digest]
        else
          @misses += 1
          MISS
        end
      end
      cached.equal?(MISS) ? nil : cached
    end

    # Hash-compatible write. Does not change hit/miss counters.
    def []=(key, value)
      @lock.synchronize { @entries[digest_for(key)] = value }
    end

    # Return the cached value for +key+ or compute and store it with the
    # block, recording the miss timing in +parse_seconds+.
    def fetch(key)
      digest = digest_for(key)
      cached = @lock.synchronize do
        if @entries.key?(digest)
          @hits += 1
          @entries[digest]
        else
          @misses += 1
          MISS
        end
      end
      return cached unless cached.equal?(MISS)

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      value = yield
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      @lock.synchronize do
        @entries[digest] = value
        @parse_seconds += elapsed
      end
      value
    end

    # Parse +text+ in +format+ through the cache; repeat parses of the same
    # content/format/options are cache hits.
    def parse(text, format:, context: Ceradoc.context, **options)
      fetch([format.to_sym, text, options]) do
        Ceradoc.parse(text, format: format, context: context, **options)
      end
    end

    # @return [Stats]
    def stats
      @lock.synchronize do
        Stats.new(hits: @hits, misses: @misses, size: @entries.size,
                  parse_seconds: @parse_seconds)
      end
    end

    def hits
      @lock.synchronize { @hits }
    end

    def misses
      @lock.synchronize { @misses }
    end

    def size
      @lock.synchronize { @entries.size }
    end

    def clear
      @lock.synchronize do
        @entries.clear
        @hits = 0
        @misses = 0
        @parse_seconds = 0.0
      end
      self
    end

    private

    def digest_for(key)
      if key.is_a?(Array) && key.length >= 2
        format, text, options = key
        options ||= {}
        Digest::SHA256.hexdigest("#{format}\0#{options.inspect}\0#{text}")
      else
        Digest::SHA256.hexdigest(key.to_s)
      end
    end
  end
end
