# frozen_string_literal: true

module Ceradoc
  class Cache
    # The CLI side of the conversion cache (#763): wires `--cache DIR`,
    # `--no-cache` and `--stats` into `ceradoc convert` (single file and
    # `--batch`). Included by {Ceradoc::CLI}; the methods read the CLI's
    # +options+ and call its conversion helpers.
    module CLI
      # Declare the cache options on the including Thor command class.
      #
      # @param base [Class] the Thor command class
      def self.included(base)
        base.option :cache,
                    desc: 'Directory of the content-addressed conversion cache',
                    type: :string
        base.option :no_cache,
                    desc: 'Disable the conversion cache (overrides --cache)',
                    type: :boolean, default: false
        base.option :stats,
                    desc: 'Print conversion cache statistics to stderr (requires --cache)',
                    type: :boolean, default: false
      end

      private

      # Validate the cache flags: --stats needs an active --cache.
      def validate_cache_options!
        return unless options[:stats]
        return if options[:cache] && !options[:no_cache]

        error 'Error: --stats requires --cache DIR.'
        exit 1
      end

      # The cache the conversion runs against, or nil when no --cache was
      # given, --no-cache disables it, or registered hooks make the output
      # depend on more than the key's inputs.
      #
      # @return [Ceradoc::Cache, nil]
      def conversion_cache
        return nil if options[:no_cache] || !options[:cache] || Ceradoc::Hooks.list.any?

        @conversion_cache ||= Ceradoc::Cache.new(options[:cache])
      end

      # Convert one file with the cache around it. Returns
      # +[document, output]+; +document+ is nil when a cache hit served
      # the output and no fidelity report needs the parsed model.
      #
      # @return [Array(CoreModel::Base, String)]
      def convert_cached(file, source_format, target_format, reporting)
        cache = conversion_cache
        key = cache && single_key_for(file, source_format, target_format)
        if key && !reporting
          output = cache.fetch(key, from: source_format, to: target_format) do
            uncached_convert(file, source_format, target_format)
          end
          return [nil, output]
        end
        unless reporting
          fast = native_convert_result(file, source_format, target_format)
          return [nil, fast] if fast
        end

        doc = parse_for_convert(file, source_format)
        opts = build_convert_options
        output =
          if key
            cache.fetch(key, from: source_format, to: target_format) do
              Ceradoc.serialize(doc, to: target_format, **opts)
            end
          else
            Ceradoc.serialize(doc, to: target_format, **opts)
          end
        [doc, output]
      end

      # Convert +inputs+ through +batch+, consulting and populating the
      # cache per document on the caller Ractor; the worker Ractors only
      # convert cache misses.
      #
      # @return [Array<Ceradoc::Batch::Result>] one per input, in input order
      def convert_batch_cached(batch, inputs, from:, to:)
        cache = conversion_cache
        return batch.convert_all(inputs, from: from, to: to) unless cache

        sources = inputs.map { |input| batch_source(input, from) }
        keys = inputs.each_index.map { |index| batch_key_for(inputs[index], sources[index], to) }
        cached = keys.map { |key| key && cache.lookup(key) }
        results = Array.new(inputs.size)
        misses = []
        inputs.each_index do |index|
          if cached[index].nil?
            misses << index
          else
            results[index] = Ceradoc::Batch::Result.record(inputs[index]) { cached[index] }
          end
        end
        store_batch_results(cache, results, keys, batch, inputs, misses,
                            from: from, sources: sources, to: to)
        results
      end

      # Print the cache counters to stderr: stdout carries the converted
      # document or the batch summary, byte-identical either way.
      def report_cache_stats
        return unless options[:stats]

        cache = conversion_cache
        warn "cache: #{cache.stats}" if cache
      end

      # The uncached conversion: the native fast path when it applies,
      # else parse (with include resolution) and serialize.
      def uncached_convert(file, source_format, target_format)
        fast = native_convert_result(file, source_format, target_format)
        return fast if fast

        doc = parse_for_convert(file, source_format)
        Ceradoc.serialize(doc, to: target_format, **build_convert_options)
      end

      def parse_for_convert(file, source_format)
        doc = Ceradoc.parse_file(file, format: source_format)
        options[:resolve_includes] ? resolve_includes!(doc, file) : doc
      end

      # The single-file conversion key, or nil when the conversion cannot
      # be keyed: include resolution reads other files, and a missing
      # input has no bytes.
      def single_key_for(file, source_format, target_format)
        return nil if options[:resolve_includes]
        return nil unless File.exist?(file)

        Ceradoc::Cache.key(input: File.binread(file), from: source_format,
                           to: target_format, options: build_convert_options)
      end

      # The source format of a batch input: its own override, the batch
      # --from, or the format detected from its path.
      def batch_source(input, from)
        input.format || from || Ceradoc.detect_format(input.path.to_s)
      end

      # The batch input's conversion key, or nil when its source format
      # or bytes cannot be determined.
      def batch_key_for(input, source, to)
        return nil unless source
        return nil if input.path && !input.text && !File.exist?(input.path)

        text = input.text || File.binread(input.path)
        Ceradoc::Cache.key(input: text, from: source, to: to, options: input.options)
      end

      def store_batch_results(cache, results, keys, batch, inputs, misses,
                              from:, sources:, to:)
        return if misses.empty?

        missed_inputs = misses.map { |index| inputs[index] }
        missed_results = batch.convert_all(missed_inputs, from: from, to: to)
        misses.each_with_index do |index, position|
          result = missed_results[position]
          results[index] = result
          cache.store(keys[index], result.output, from: sources[index], to: to) if result.ok? && keys[index]
        end
      end
    end
  end
end
