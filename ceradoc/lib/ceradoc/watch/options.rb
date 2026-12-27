# frozen_string_literal: true

module Ceradoc
  module Watch
    # Everything a watch session needs, resolved once from the CLI flags
    # or the caller's keywords: the conversion lane, where the outputs
    # go, the poll cadence, the lint and format-check gates and the
    # `--fail-on` threshold. A frozen value object — the session reads
    # it, never writes it.
    class Options
      # Seconds between mtime sweeps.
      DEFAULT_INTERVAL = 0.5
      # The quiet window that ends a burst of saves.
      DEFAULT_DEBOUNCE = 0.1
      # The lowest severity that fails a pass by default.
      DEFAULT_FAIL_ON = 'error'
      # `--fail-on any`: every finding fails, whatever its severity.
      FAIL_ON_ANY = 'any'
      # The severity names `--fail-on` accepts, most severe first, plus `any`.
      FAIL_ON_VALUES = (Lint::Diagnostic::SEVERITIES + [FAIL_ON_ANY]).freeze

      # @return [Symbol] target format
      attr_reader :to
      # @return [Symbol, nil] source format; nil detects from each extension
      attr_reader :from
      # @return [String, nil] absolute directory outputs are written to
      attr_reader :output_dir
      # @return [Float] seconds between mtime sweeps
      attr_reader :interval
      # @return [Float] quiet window that ends a burst of saves
      attr_reader :debounce
      # @return [String] lowest severity that fails (see {#threshold_index})
      attr_reader :fail_on
      # @return [Boolean] lint each rebuilt file
      attr_reader :lint
      # @return [Boolean] report rebuilt files that are not canonical
      attr_reader :fmt_check
      # @return [Boolean] splice include:: targets into each rebuilt file
      attr_reader :resolve_includes
      # @return [Symbol] missing-include policy for the resolver
      attr_reader :missing_include
      # @return [String, nil] include-resolution base directory
      attr_reader :base_dir
      # @return [Hash] conversion options passed to `serialize`
      attr_reader :convert_options
      # @return [Ceradoc::Context] the Context conversions run on
      attr_reader :context

      # @param to [Symbol, String] target format (required)
      # @param from [Symbol, String, nil] source format; nil detects
      # @param output_dir [String, nil] directory outputs are written to
      # @param interval [Numeric] seconds between mtime sweeps
      # @param debounce [Numeric] quiet window that ends a burst of saves
      # @param fail_on [String] lowest severity that fails: a severity
      #   name or `any`
      # @param lint [Boolean] lint each rebuilt file
      # @param fmt_check [Boolean] report non-canonical rebuilt files
      # @param resolve_includes [Boolean] resolve includes during rebuild
      # @param missing_include [Symbol, String] missing-include policy
      # @param base_dir [String, nil] include-resolution base directory
      # @param convert_options [Hash] options for `serialize`
      # @param context [Ceradoc::Context]
      # @raise [ArgumentError] on a missing `to:` or an unknown `--fail-on`
      # @raise [ArgumentError] when `to:` is not a writable format
      def initialize(to:, from: nil, output_dir: nil, interval: DEFAULT_INTERVAL,
                     debounce: DEFAULT_DEBOUNCE, fail_on: DEFAULT_FAIL_ON,
                     lint: false, fmt_check: false, resolve_includes: true,
                     missing_include: :error, base_dir: nil, convert_options: {},
                     context: Ceradoc.context)
        raise ArgumentError, 'to: the target format is required' if to.nil?

        @context = context
        @to = normalize_target(to)
        @from = from && context.normalize_format(from)
        @output_dir = output_dir && File.expand_path(output_dir)
        @interval = positive_seconds(:interval, interval)
        @debounce = non_negative_seconds(:debounce, debounce)
        @fail_on = validated_fail_on(fail_on)
        @lint = lint
        @fmt_check = fmt_check
        @resolve_includes = resolve_includes
        @missing_include = missing_include.to_sym
        @base_dir = base_dir && File.expand_path(base_dir)
        @convert_options = convert_options.freeze
        freeze
      end

      # The severity index of `fail_on` in the diagnostic severity order
      # (0 = error, 1 = warning, ...), or nil when every finding fails
      # (`any`).
      #
      # @return [Integer, nil]
      def threshold_index
        return nil if @fail_on.empty? || @fail_on == FAIL_ON_ANY

        Lint::Diagnostic::SEVERITIES.index(@fail_on)
      end

      private

      def normalize_target(to)
        target = @context.normalize_format(to)
        raise ArgumentError, "to: #{target.inspect} is not a writable format" unless @context.serialize_format?(target)

        target
      end

      def positive_seconds(name, value)
        seconds = Float(value)
        raise ArgumentError, "#{name}: must be positive" unless seconds.positive?

        seconds
      end

      def non_negative_seconds(name, value)
        seconds = Float(value)
        raise ArgumentError, "#{name}: must not be negative" if seconds.negative?

        seconds
      end

      def validated_fail_on(fail_on)
        value = fail_on.to_s
        return value if FAIL_ON_VALUES.include?(value)

        raise ArgumentError,
              "fail_on: unknown severity #{value.inspect} " \
              "(#{FAIL_ON_VALUES.join(', ')})"
      end
    end
  end
end
