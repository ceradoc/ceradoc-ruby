# frozen_string_literal: true

require 'securerandom'

module Ceradoc
  # Plugin lifecycle hooks. Hook state lives in a {Hooks::Registry}
  # owned by a {Context}; the module-level API operates on the default
  # Context ({Ceradoc.context}), so hooks registered in one Ractor never
  # leak into another.
  module Hooks
    HOOK_POINTS = {
      before_parse: 'Called before parsing text content. Receives (content, format:, **options). Should return modified content.',
      after_parse: 'Called after parsing. Receives (model, format:, **options). Should return modified model.',
      before_transform: 'Called before transforming model. Receives (model, direction:, **options). Should return modified model.',
      after_transform: 'Called after transforming model. Receives (model, direction:, **options). Should return modified model.',
      before_serialize: 'Called before serializing model. Receives (model, format:, **options). Should return modified model.',
      after_serialize: 'Called after serializing. Receives (output, format:, **options). Should return modified output.',
      on_error: 'Called when an error occurs. Receives (error, context). Can re-raise or return fallback value.'
    }.freeze

    class << self
      # When true, a failing hook callback raises instead of being
      # logged and skipped (per Context).
      def strict_mode
        Ceradoc.context.hooks.strict_mode
      end

      def strict_mode=(value)
        Ceradoc.context.hooks.strict_mode = value
      end

      def register(hook_point, priority: 100, name: nil, &)
        Ceradoc.context.hooks.register(hook_point, priority: priority, name: name, &)
      end

      def remove(hook_point, hook_id)
        Ceradoc.context.hooks.remove(hook_point, hook_id)
      end

      def clear(hook_point)
        Ceradoc.context.hooks.clear(hook_point)
      end

      def clear_all
        Ceradoc.context.hooks.clear_all
      end

      def registered?(hook_point)
        Ceradoc.context.hooks.registered?(hook_point)
      end

      def list(hook_point = nil)
        Ceradoc.context.hooks.list(hook_point)
      end

      def diagnostics(hook_point = nil)
        Ceradoc.context.hooks.diagnostics(hook_point)
      end

      def clear_diagnostics
        Ceradoc.context.hooks.clear_diagnostics
      end

      def current_document
        Ceradoc.context.hooks.document
      end

      def with_document(document, &)
        Ceradoc.context.hooks.with_document(document, &)
      end

      def invoke(hook_point, *, **)
        Ceradoc.context.hooks.invoke(hook_point, *, **)
      end

      def with_hooks(hook_point, *args, **kwargs)
        Ceradoc.context.hooks.with_hooks(hook_point, *args, **kwargs) { |*modified| yield(*modified) }
      end

      def documentation(hook_point = nil)
        if hook_point
          validate_hook_point!(hook_point)
          HOOK_POINTS[hook_point]
        else
          HOOK_POINTS.dup
        end
      end

      def validate_hook_point!(hook_point)
        return if HOOK_POINTS.key?(hook_point)

        valid_points = HOOK_POINTS.keys.join(', ')
        raise ArgumentError,
              "Unknown hook point: #{hook_point}. Valid points: #{valid_points}"
      end
    end

    # Ordered hook callbacks for one Context.
    class Registry
      def initialize
        @registry = {}
        @sequence_counter = nil
        @strict_mode = false
        @diagnostics = []
        @document = nil
      end

      # @return [Boolean] see Hooks.strict_mode
      attr_accessor :strict_mode

      # @return [Object, nil] the document currently being processed by a
      #   caller using {#with_document}
      attr_reader :document

      # Structured diagnostics for hook failures in this Context.
      # @param hook_point [Symbol, nil] filter to one hook point when given
      # @return [Array<Ceradoc::Lint::Diagnostic>]
      def diagnostics(hook_point = nil)
        return Array(@diagnostics) unless hook_point

        Array(@diagnostics).select do |diagnostic|
          diagnostic.params.any? do |param|
            param.name == 'hook_point' && param.value == hook_point.to_s
          end
        end
      end

      def clear_diagnostics
        @diagnostics = []
      end

      # Run a block with +document+ exposed as the current plugin
      # document context; restores the previous document on exit.
      def with_document(document)
        previous = @document
        @document = document
        yield
      ensure
        @document = previous
      end

      def register(hook_point, priority: 100, name: nil, &block)
        Hooks.validate_hook_point!(hook_point)
        raise ArgumentError, "Block required for hook registration: #{hook_point}" unless block

        hook_id = name || "#{hook_point}_#{SecureRandom.hex(8)}"
        hooks = @registry[hook_point] || []
        source_file, source_line = block.source_location
        hooks += [{ id: hook_id, priority: priority, sequence: next_sequence,
                    callback: block, source_file: source_file,
                    source_line: source_line }]
        @registry[hook_point] = hooks.sort_by { |h| [h[:priority], h[:sequence]] }
        hook_id
      end

      def remove(hook_point, hook_id)
        Hooks.validate_hook_point!(hook_point)
        return false unless @registry[hook_point]

        original_size = @registry[hook_point].size
        @registry[hook_point].reject! { |h| h[:id] == hook_id }
        @registry[hook_point].size < original_size
      end

      def clear(hook_point)
        Hooks.validate_hook_point!(hook_point)
        removed = @registry[hook_point]&.size || 0
        @registry.delete(hook_point)
        removed
      end

      def clear_all
        total = @registry.values.sum(&:size)
        @registry = {}
        @sequence_counter = nil
        total
      end

      def registered?(hook_point)
        Hooks.validate_hook_point!(hook_point)
        @registry[hook_point]&.any? || false
      end

      def list(hook_point = nil)
        if hook_point
          Hooks.validate_hook_point!(hook_point)
          @registry[hook_point]&.map { |h| h.merge(point: hook_point) } || []
        else
          @registry.flat_map do |point, hooks|
            hooks.map { |h| h.merge(point: point) }
          end
        end
      end

      def invoke(hook_point, *args, **kwargs)
        Hooks.validate_hook_point!(hook_point)
        hooks = @registry[hook_point]
        return args.first if hooks.nil? || hooks.empty?

        result = args.first
        hooks.each { |hook| result = invoke_hook(hook_point, hook, result, kwargs) }
        result
      end

      def with_hooks(hook_point, *args, **kwargs)
        Hooks.validate_hook_point!(hook_point)

        modified_args = invoke(hook_point, *args, **kwargs)
        result = yield(*modified_args)

        after_point = :"after_#{hook_point.to_s.sub('before_', '')}"
        result = invoke(after_point, result, **kwargs) if HOOK_POINTS.key?(after_point)

        result
      rescue StandardError => e
        invoke_error_hooks(e, hook_point, args, kwargs)
      end

      private

      def next_sequence
        @sequence_counter = (@sequence_counter || 0) + 1
      end

      def invoke_hook(hook_point, hook, result, kwargs)
        callback = hook[:callback]
        arity = callback.arity

        if kwargs.empty?
          case arity
          when 0
            callback.call
          else
            callback.call(result)
          end
        else
          callback.call(result, **kwargs)
        end
      rescue StandardError => e
        record_failure(hook_point, hook, e)
        raise if @strict_mode

        Ceradoc::Logger.warn("Hook failed: #{e.message}")
        result
      end

      def record_failure(hook_point, hook, error)
        @diagnostics << Lint::HookRules.diagnostic(
          Lint::HookRules::HookFailed,
          hook_point: hook_point,
          hook_id: hook[:id],
          error: error,
          source: hook[:source_file],
          line: hook[:source_line]
        )
      end

      def invoke_error_hooks(error, hook_point, args, kwargs)
        context = {
          hook_point: hook_point,
          args: args,
          kwargs: kwargs
        }

        if @registry[:on_error]&.any?
          @registry[:on_error].each do |hook|
            result = hook[:callback].call(error, context)
            return result if result
          end
        end

        raise error
      end
    end
  end
end
