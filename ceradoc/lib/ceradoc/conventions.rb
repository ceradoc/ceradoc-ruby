# frozen_string_literal: true

module Ceradoc
  # Data-defined per-format syntax convention tables (#804).
  #
  # Every input format carries its syntax conventions — admonition styles,
  # paragraph prefixes, block delimiters, macros, and so on — as plain
  # data in a {Conventions::Registry}, not as constants scattered across
  # parser and transformer code. The built-in table lives in
  # {Conventions::Defaults}, is deeply frozen and is shared read-only by
  # every Ractor.
  #
  # The registry is layered: the built-in data is the +:default+ layer,
  # and callers add named layers with {.register} (extend) or
  # {.override} (replace). Mutations return a new frozen registry, so a
  # registry is safe to share across Ractors; the module-level registry is
  # stored per Ractor (via {RactorSupport}), the same isolation model the
  # other runtime extension tables use.
  #
  # Unknown values are first-class diagnostics: querying a convention
  # value that is not in the table returns a {Result} whose diagnostics
  # carry the format, the layer that supplied the table, and the caller's
  # position (line/column or path).
  #
  # @example Querying a built-in convention
  #   Ceradoc::Conventions.fetch(:asciidoc, :admonition_styles)
  #   # => ["note", "tip", "warning", "caution", "important", ...]
  #
  # @example Extending and overriding as data
  #   Ceradoc::Conventions.register(:asciidoc, layer: :house,
  #                                 admonition_styles: %w[danger safety])
  #   Ceradoc::Conventions.override(:markdown, layer: :house,
  #                                 admonition_styles: %w[note warning])
  #
  # @example Reporting an unknown value at a position
  #   result = Ceradoc::Conventions.query(:asciidoc, :admonition_styles,
  #                                       'danger', line: 4, column: 1)
  #   result.known?       # => false
  #   result.diagnostics  # => [Ceradoc::Conventions::Diagnostic]
  module Conventions
    autoload :Defaults, "#{__dir__}/conventions/defaults"
    autoload :Diagnostic, "#{__dir__}/conventions/diagnostic"
    autoload :Registry, "#{__dir__}/conventions/registry"
    autoload :Result, "#{__dir__}/conventions/result"

    STATE_KEY = :ceradoc_conventions_registry
    private_constant :STATE_KEY

    class << self
      # The shared, frozen built-in registry. Read-only across Ractors.
      #
      # @return [Registry]
      def default_registry
        Defaults::REGISTRY
      end

      # The current Ractor's registry: built-ins plus this Ractor's
      # registered layers.
      #
      # @return [Registry]
      def registry
        RactorSupport.fetch(STATE_KEY) { default_registry }
      end

      # @return [Array<Symbol>] formats with a convention table
      def formats
        registry.formats
      end

      # @param format [Symbol, nil] restrict to one format
      # @return [Array<Symbol>] registered layer names
      def layers(format = nil)
        registry.layers(format: format)
      end

      # The raw convention data for +format+/+kind+, or nil when unknown.
      #
      # @param format [Symbol, String]
      # @param kind [Symbol, String]
      # @return [Object, nil]
      def fetch(format, kind)
        registry.fetch(format, kind)
      end

      # The full convention table for +format+, or nil when unknown.
      def table(format)
        registry.table(format)
      end

      # The layer that supplied the current entry for +format+/+kind+.
      def origin(format, kind)
        registry.origin(format, kind)
      end

      # True when +value+ is a known value/key of the convention.
      def known?(format, kind, value)
        registry.known?(format, kind, value)
      end

      # Query a convention table or a single value. Unknown formats,
      # kinds and values return a {Result} carrying a positioned
      # {Diagnostic}.
      #
      # @return [Result]
      def query(format, kind = nil, value = nil, **position)
        registry.query(format, kind, value, **position)
      end

      # The unknown-value diagnostics for one query (empty when known).
      #
      # @return [Array<Diagnostic>]
      def validate(format, kind, value, **position)
        registry.validate(format, kind, value, **position)
      end

      # Extend a convention in this Ractor's registry. Lists append unseen
      # values; maps merge unseen keys. Returns the new registry.
      #
      # @param format [Symbol, String]
      # @param conventions [Hash, nil] convention data (kind => value)
      # @param layer [Symbol] origin layer name (default: +:extension+)
      # @param keywords [Hash] convention data as keyword arguments
      # @return [Registry]
      def register(format, conventions = nil, layer: :extension, **keywords)
        store(registry.register(format, conventions, layer: layer, **keywords))
      end

      # Replace the convention data for the given kinds in this Ractor's
      # registry. Returns the new registry.
      #
      # @return [Registry]
      def override(format, conventions = nil, layer: :override, **keywords)
        store(registry.override(format, conventions, layer: layer, **keywords))
      end

      # Reset this Ractor's registry to the shared default.
      #
      # @return [Registry]
      def reset!
        store(default_registry)
      end

      private

      def store(new_registry)
        RactorSupport.store(STATE_KEY, new_registry)
        new_registry
      end
    end
  end
end
