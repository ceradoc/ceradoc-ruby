# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Serializer
      module Serializers
        module Inline
          # Serializer for the Metanorma inline macro form
          # `name:target[text]`.
          class Macro < Base
            def to_adoc(model, _options = {})
              "#{model.name}:#{model.target}[#{model.text}]"
            end
          end
        end

        # Self-register this serializer
        ElementRegistry.register(Ceradoc::AsciiDoc::Model::Inline::Macro,
                                 Inline::Macro)
      end
    end
  end
end
