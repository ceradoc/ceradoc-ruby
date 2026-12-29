# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Serializer
      module Serializers
        class NamedAttribute < Base
          def to_adoc(model, _options = {})
            if model.value.length == 1
              "#{model.name}=#{quote_named_value(model.value.first.to_s)}"
            else
              "#{model.name}=\"#{model.value.join(' ')}\""
            end
          end

          private

          # A comma or `]` ends an unquoted attribute-list value, so such a
          # value is written quoted (`options="header,footer"`), #756.
          def quote_named_value(value)
            return value if value.length >= 2 &&
                            ((value.start_with?('"') && value.end_with?('"')) ||
                             (value.start_with?("'") && value.end_with?("'")))

            needs_quotes = value.include?(',') || value.include?(']') ||
                           value.start_with?(' ') || value.end_with?(' ') ||
                           value.include?("\n")
            return value unless needs_quotes
            return "\"#{value}\"" unless value.include?('"')

            "'#{value.delete("'")}'"
          end
        end
      end

      # Self-register this serializer
      ElementRegistry.register(Ceradoc::AsciiDoc::Model::NamedAttribute, Serializers::NamedAttribute)
    end
  end
end
