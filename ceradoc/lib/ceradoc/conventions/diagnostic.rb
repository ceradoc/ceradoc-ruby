# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Conventions
    # A positioned diagnostic for an unknown convention value, kind or
    # format. Carries the format and the layer origin of the table that
    # was consulted, plus the caller's position (line/column and/or path).
    #
    # A lutaml model: serialization and equality are framework-generated
    # from the declarations below.
    class Diagnostic < Lutaml::Model::Serializable
      UNKNOWN_VALUE = 'CONV001'
      UNKNOWN_KIND = 'CONV002'
      UNKNOWN_FORMAT = 'CONV003'

      CODES = [UNKNOWN_VALUE, UNKNOWN_KIND, UNKNOWN_FORMAT].freeze

      attribute :code, :string
      attribute :format, :string
      attribute :layer, :string
      attribute :kind, :string
      attribute :value, :string
      attribute :message, :string
      attribute :line, :integer
      attribute :column, :integer
      attribute :path, :string

      key_value do
        map 'code', to: :code
        map 'format', to: :format
        map 'layer', to: :layer
        map 'kind', to: :kind
        map 'value', to: :value
        map 'message', to: :message
        map 'line', to: :line
        map 'column', to: :column
        map 'path', to: :path
      end

      class << self
        def unknown_value(format:, layer:, kind:, value:, line: nil,
                          column: nil, path: nil)
          new(
            code: UNKNOWN_VALUE,
            format: format.to_s,
            layer: layer&.to_s,
            kind: kind.to_s,
            value: value.to_s,
            message: "unknown #{kind} value #{value.inspect} for format " \
                     "#{format}#{layer_suffix(layer)}",
            line: line, column: column, path: path
          )
        end

        def unknown_kind(format:, kind:, layer: nil, line: nil,
                         column: nil, path: nil)
          new(
            code: UNKNOWN_KIND,
            format: format.to_s,
            layer: layer&.to_s,
            kind: kind.to_s,
            message: "unknown convention #{kind} for format #{format}" \
                     "#{layer_suffix(layer)}",
            line: line, column: column, path: path
          )
        end

        def unknown_format(format:, layer: nil, line: nil, column: nil,
                           path: nil)
          new(
            code: UNKNOWN_FORMAT,
            format: format.to_s,
            layer: layer&.to_s,
            message: "unknown format #{format} in the convention registry" \
                     "#{layer_suffix(layer)}",
            line: line, column: column, path: path
          )
        end

        private

        def layer_suffix(layer)
          layer ? " (layer #{layer})" : ''
        end
      end

      def located?
        !line.nil? || !column.nil? || !path.nil?
      end

      def to_s
        location = []
        location << path if path
        location << line if line
        location << column if line && column
        prefix = location.empty? ? '' : "#{location.join(':')}: "
        "#{prefix}[#{code}] #{message}"
      end
    end
  end
end
