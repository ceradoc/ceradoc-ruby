# frozen_string_literal: true

require 'fileutils'
require 'tempfile'
require 'time'

module Ceradoc
  # Content-addressed conversion cache (#763).
  #
  # `ceradoc convert --cache DIR` and `Ceradoc::Cache` store converted
  # output under a deterministic key: the input bytes, the source and
  # target formats, the normalized conversion options, the Ceradoc
  # version and the sealed grammar artifact checksums of the formats
  # involved ({Cache::Key}). The same inputs always give the same key; a
  # different option, version or artifact gives a different one.
  #
  # Entries live at `DIR/<2 hex>/<digest>.json` and carry the converted
  # text plus a small metadata record (key, formats, created). Writes
  # are atomic — a temp file in the entry's own directory renamed into
  # place — so a concurrent watch or a crash cannot leave a torn entry.
  #
  # @example
  #   cache = Ceradoc::Cache.new('tmp/cache')
  #   key = Ceradoc::Cache.key(input: text, from: :markdown, to: :html)
  #   html = cache.fetch(key, from: :markdown, to: :html) do
  #     Ceradoc.convert(text, from: :markdown, to: :html)
  #   end
  #   cache.stats.to_s # => "hits=0 misses=1 size=1"
  class Cache
    autoload :Artifacts, "#{__dir__}/cache/artifacts"
    autoload :CLI, "#{__dir__}/cache/cli"
    autoload :Entry, "#{__dir__}/cache/entry"
    autoload :Key, "#{__dir__}/cache/key"
    autoload :Stats, "#{__dir__}/cache/stats"

    # A cache key is a SHA-256 hex digest: the only name an entry path is
    # derived from, so a caller-supplied key cannot address outside the
    # cache directory.
    KEY_FORMAT = /\A[0-9a-f]{64}\z/

    # @return [String] absolute path of the cache directory
    attr_reader :dir

    # @param dir [String] cache directory; created on the first write
    # @raise [ArgumentError] when no directory is given
    def initialize(dir)
      raise ArgumentError, 'a cache directory is required' if dir.nil? || dir.to_s.empty?

      @dir = File.expand_path(dir.to_s)
      @hits = 0
      @misses = 0
      @lock = Mutex.new
    end

    # Derive the deterministic key of a conversion.
    #
    # @param input [String] the input bytes
    # @param from [Symbol, String] source format
    # @param to [Symbol, String] target format
    # @param options [Hash] conversion options (normalized before keying)
    # @param version [String] Ceradoc version (default {Ceradoc::VERSION})
    # @param artifacts [Hash, nil] sealed artifact checksums to use
    #   instead of the real ones (format => checksum)
    # @return [String] 64-hex SHA-256 digest
    def self.key(input:, from:, to:, options: {}, version: Ceradoc::VERSION, artifacts: nil)
      Key.build(input: input, from: from, to: to, options: options,
                version: version, artifacts: artifacts)
    end

    # Return the cached value of +key+, or compute it with the block,
    # store it and return it.
    #
    # @param key [String] cache key
    # @param from [Symbol, String, nil] source format for the entry record
    # @param to [Symbol, String, nil] target format for the entry record
    # @yieldreturn [String] the value to cache on a miss
    # @return [String] the cached or computed value
    def fetch(key, from: nil, to: nil)
      cached = lookup(key)
      return cached unless cached.nil?

      value = yield
      store(key, value, from: from, to: to)
      value
    end

    # Read the cached value of +key+, counting a hit or a miss. A
    # missing, unreadable or corrupt entry is a miss.
    #
    # @param key [String] cache key
    # @return [String, nil] cached value, nil on a miss
    def lookup(key)
      value = read_entry(entry_path(key))
      count(value.nil? ? :misses : :hits)
      value
    end

    # Store +value+ under +key+, atomically. Returns +value+.
    #
    # @param key [String] cache key
    # @param value [String] converted output
    # @param from [Symbol, String, nil] source format for the entry record
    # @param to [Symbol, String, nil] target format for the entry record
    # @return [String] +value+
    def store(key, value, from: nil, to: nil)
      path = entry_path(key)
      entry = Entry.new(key: key, source_format: from&.to_s, target_format: to&.to_s,
                        created: Time.now.utc.iso8601, content: value.to_s)
      write_atomically(path, entry.to_json)
      value
    end

    # Remove every cache entry and reset the counters.
    #
    # @return [Integer] number of entries removed
    def clear
      paths = entry_paths
      paths.each { |path| File.delete(path) if File.file?(path) }
      prune_empty_prefixes
      reset_counters
      paths.size
    end

    # The counters of this cache instance plus the entry count on disk.
    #
    # @return [Stats]
    def stats
      Stats.new(hits: hits, misses: misses, size: size)
    end

    # @return [Integer] number of entries on disk
    def size
      entry_paths.size
    end

    # @return [Integer] hits since construction or the last clear
    def hits
      @lock.synchronize { @hits }
    end

    # @return [Integer] misses since construction or the last clear
    def misses
      @lock.synchronize { @misses }
    end

    private

    def count(counter)
      @lock.synchronize do
        if counter == :hits
          @hits += 1
        else
          @misses += 1
        end
      end
    end

    def reset_counters
      @lock.synchronize do
        @hits = 0
        @misses = 0
      end
    end

    # DIR/<2 hex>/<digest>.json — the prefix fans entries over 256
    # subdirectories so a large cache stays flat.
    def entry_path(key)
      digest = key.to_s
      raise ArgumentError, "invalid cache key: #{key.inspect}" unless KEY_FORMAT.match?(digest)

      File.join(dir, digest[0, 2], "#{digest}.json")
    end

    def entry_paths
      return [] unless File.directory?(dir)

      Dir.glob(File.join(dir, '*', '*.json')).select do |path|
        KEY_FORMAT.match?(File.basename(path, '.json')) &&
          File.basename(File.dirname(path)).length == 2
      end
    end

    def prune_empty_prefixes
      return unless File.directory?(dir)

      Dir.children(dir).each do |name|
        path = File.join(dir, name)
        Dir.rmdir(path) if File.directory?(path) && Dir.empty?(path)
      rescue SystemCallError
        nil
      end
    end

    def read_entry(path)
      return nil unless File.file?(path)

      Entry.from_json(File.read(path)).content
    rescue StandardError
      nil
    end

    # Write to a temp file in the entry's own directory, then rename it
    # into place: a reader sees either the old entry or the complete new
    # one, never a torn write.
    def write_atomically(path, content)
      directory = File.dirname(path)
      FileUtils.mkdir_p(directory)
      tempfile = Tempfile.new(['.ceradoc-cache-', '.tmp'], directory)
      begin
        tempfile.write(content)
        tempfile.close
        File.rename(tempfile.path, path)
      ensure
        tempfile.close unless tempfile.closed?
        FileUtils.rm_f(tempfile.path)
      end
    end
  end
end
