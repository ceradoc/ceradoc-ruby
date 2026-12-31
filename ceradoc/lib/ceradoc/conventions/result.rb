# frozen_string_literal: true

module Ceradoc
  module Conventions
    # The result of a convention query: the resolved value (or convention
    # data), the layer that supplied it, and any unknown-value
    # diagnostics for the queried position.
    class Result
      attr_reader :value, :layer, :diagnostics
      alias data value

      def initialize(value: nil, layer: nil, diagnostics: [])
        @value = value
        @layer = layer
        @diagnostics = Array(diagnostics).freeze
        freeze
      end

      def known?
        diagnostics.empty? && !value.nil?
      end
    end
  end
end
