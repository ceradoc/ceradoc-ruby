# frozen_string_literal: true

module Ceradoc
  module Conventions
    # Immutable per-format convention table registry.
    #
    # A registry is layered: the built-in data enters as the +:default+
    # layer, and {#register} / {#override} return a new frozen registry
    # with the caller's layer applied. Nothing is mutated in place, so
    # any registry can be shared read-only across Ractors.
    #
    # Every kind is plain data — a list, a mapping, or a scalar. Each
    # item remembers the layer that supplied it, and each kind remembers
    # the layer that last touched it (its origin), so unknown-value
    # diagnostics report both the format and the layer origin.
    class Registry
      DEFAULT_LAYER = :default

      UNDEFINED = Object.new.freeze
      private_constant :UNDEFINED

      # One value (list item or map entry) tagged with its origin layer.
      class Item
        attr_reader :key, :value, :layer

        def initialize(key:, value:, layer:)
          @key = key
          @value = value
          @layer = layer
          freeze
        end
      end

      # The convention data for one format + kind.
      class Entry
        attr_reader :kind, :shape, :origin, :items, :scalar

        def initialize(kind:, shape:, origin:, items: {}, scalar: nil)
          @kind = kind
          @shape = shape
          @origin = origin
          @items = items
          @scalar = scalar
          freeze
        end

        def self.from_raw(kind, raw, layer:)
          case raw
          when Array
            items = {}
            raw.each do |value|
              tokens = tokenize(value)
              items[tokens] ||= Item.new(key: nil, value: value, layer: layer)
            end
            new(kind: kind, shape: :list, origin: layer, items: items.freeze)
          when Hash
            items = {}
            raw.each do |key, value|
              items[tokenize(key)] = Item.new(key: key, value: value, layer: layer)
            end
            new(kind: kind, shape: :map, origin: layer, items: items.freeze)
          else
            new(kind: kind, shape: :scalar, origin: layer,
                scalar: Item.new(key: nil, value: raw, layer: layer))
          end
        end

        def self.tokenize(value)
          value.to_s.downcase
        end

        def data
          case shape
          when :list then items.each_value.map(&:value).freeze
          when :map
            items.each_with_object({}) do |(_, item), map|
              map[item.key] = item.value
            end.freeze
          when :scalar then scalar.value
          end
        end

        def resolve(value)
          token = self.class.tokenize(value)
          case shape
          when :list, :map then items[token]
          when :scalar
            scalar if scalar && self.class.tokenize(scalar.value) == token
          end
        end

        def extend_with(raw, layer:)
          incoming = self.class.from_raw(kind, raw, layer: layer)
          if shape != incoming.shape
            raise ArgumentError,
                  "convention #{kind} is a #{shape}; cannot extend it with " \
                  "#{incoming.shape} data (use override)"
          end

          merged = items.dup
          incoming.items.each do |token, item|
            if shape == :list
              merged[token] ||= item
            elsif !merged.key?(token)
              merged[token] = item
            end
          end
          self.class.new(kind: kind, shape: shape, origin: layer,
                         items: merged.freeze,
                         scalar: shape == :scalar ? incoming.scalar : scalar)
        end
      end

      attr_reader :tables

      # @param tables [Hash, nil] format => { kind => raw data }
      # @param layer [Symbol] layer the initial tables belong to
      # @param parts [Hash, nil] internal reconstruction payload
      def initialize(tables = UNDEFINED, layer: DEFAULT_LAYER, parts: nil)
        if parts
          @tables = parts[:tables]
          @layers = parts[:layers]
          @format_layers = parts[:format_layers]
        else
          tables = Defaults::TABLES if tables.equal?(UNDEFINED)
          @tables = {}
          tables.each do |format, conventions|
            @tables[format.to_sym] = build_kinds(conventions, layer)
          end
          @tables.freeze
          @layers = tables.empty? ? [].freeze : [layer].freeze
          @format_layers = @tables.each_key.to_h do |format|
            [format, [layer].freeze]
          end.freeze
        end
        freeze
      end

      # All formats in the table.
      #
      # @return [Array<Symbol>]
      def formats
        @tables.keys.freeze
      end

      # Registered layer names, optionally for one format only.
      #
      # @param format [Symbol, String, nil]
      # @return [Array<Symbol>]
      def layers(format: nil)
        return @layers if format.nil?

        @format_layers[format.to_sym] || [].freeze
      end

      # The full convention table for a format: kind => data.
      #
      # @return [Hash, nil]
      def table(format)
        kinds = @tables[format.to_sym]
        return nil unless kinds

        kinds.transform_values(&:data).freeze
      end

      # The raw convention data for one kind, or nil.
      def fetch(format, kind)
        entry = entry_for(format, kind)
        entry&.data
      end

      # The layer that supplied the current entry for a kind.
      def origin(format, kind)
        entry_for(format, kind)&.origin
      end

      # True when +value+ is a known member/key of the convention.
      def known?(format, kind, value)
        entry = entry_for(format, kind)
        return false unless entry

        !entry.resolve(value).nil?
      end

      # Query the whole table, one kind, or one value.
      #
      # @param format [Symbol, String]
      # @param kind [Symbol, String, nil]
      # @param value [Object, nil]
      # @param position [Hash] line:, column:, path: for diagnostics
      # @return [Result]
      def query(format, kind = nil, value = nil, line: nil, column: nil,
                path: nil)
        format = format.to_sym
        return query_table(format, line: line, column: column, path: path) if kind.nil?

        kind = kind.to_sym
        entry = @tables.dig(format, kind)
        unless @tables.key?(format)
          return result_with(
            Diagnostic.unknown_format(format: format, line: line,
                                      column: column, path: path)
          )
        end
        unless entry
          layer = format_origin(format)
          return result_with(
            Diagnostic.unknown_kind(format: format, kind: kind, layer: layer,
                                    line: line, column: column, path: path),
            layer: layer
          )
        end

        return Result.new(value: entry.data, layer: entry.origin) if value.nil?

        item = entry.resolve(value)
        return Result.new(value: item.value, layer: item.layer) if item

        result_with(
          Diagnostic.unknown_value(format: format, layer: entry.origin,
                                   kind: kind, value: value,
                                   line: line, column: column, path: path),
          layer: entry.origin
        )
      end

      # The unknown-value diagnostics for one query (empty when known).
      #
      # @return [Array<Diagnostic>]
      def validate(format, kind, value, **position)
        query(format, kind, value, **position).diagnostics
      end

      # Return a new registry extending the named kinds. Lists append
      # unseen values; maps merge unseen keys; new kinds are added.
      #
      # @return [Registry]
      def register(format, conventions = nil, layer: :extension, **keywords)
        apply(format, conventions, keywords, layer, replace: false)
      end

      # Return a new registry replacing the named kinds.
      #
      # @return [Registry]
      def override(format, conventions = nil, layer: :override, **keywords)
        apply(format, conventions, keywords, layer, replace: true)
      end

      private

      def entry_for(format, kind)
        @tables.dig(format.to_sym, kind.to_sym)
      end

      def format_origin(format)
        Array(@format_layers[format]).last || DEFAULT_LAYER
      end

      def result_with(diagnostic, layer: nil)
        Result.new(layer: layer, diagnostics: [diagnostic])
      end

      def query_table(format, line:, column:, path:)
        kinds = @tables[format]
        unless kinds
          return result_with(
            Diagnostic.unknown_format(format: format, line: line,
                                      column: column, path: path)
          )
        end

        data = kinds.transform_values(&:data).freeze
        Result.new(value: data, layer: format_origin(format))
      end

      def build_kinds(conventions, layer)
        conventions.each_with_object({}) do |(kind, raw), kinds|
          kinds[kind.to_sym] = Entry.from_raw(kind.to_sym, raw, layer: layer)
        end.freeze
      end

      def apply(format, conventions, keywords, layer, replace:)
        data = normalize_data(conventions, keywords)
        raise ArgumentError, 'no conventions given' if data.empty?

        format = format.to_sym
        layer = layer.to_sym
        tables = @tables.dup
        kinds = (tables[format] || {}).dup
        data.each do |kind, raw|
          existing = kinds[kind]
          kinds[kind] = if replace || existing.nil?
                          Entry.from_raw(kind, raw, layer: layer)
                        else
                          existing.extend_with(raw, layer: layer)
                        end
        end
        tables[format] = kinds.freeze

        new_layers = @layers.include?(layer) ? @layers : (@layers + [layer]).freeze
        format_layers = @format_layers.dup
        touched = format_layers[format] || []
        format_layers[format] = (touched.include?(layer) ? touched : touched + [layer]).freeze

        self.class.new(parts: {
                         tables: tables.freeze,
                         layers: new_layers,
                         format_layers: format_layers.freeze
                       })
      end

      def normalize_data(conventions, keywords)
        source = conventions.is_a?(Hash) ? conventions.merge(keywords) : keywords
        source.transform_keys(&:to_sym)
      end
    end
  end
end
