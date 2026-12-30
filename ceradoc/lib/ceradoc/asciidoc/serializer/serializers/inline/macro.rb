# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Serializer
      module Serializers
        module Inline
          # Serializer for the Metanorma inline macro form
          # `name:target[text]`. The AsciiDoc index terms and the Metanorma
          # concept macro have their own notation.
          class Macro < Base
            INDEX_TERMS = {
              'index-visible' => '((%s))',
              'index-concealed' => '(((%s)))',
              'concept' => '{{%s}}'
            }.freeze

            def to_adoc(model, _options = {})
              if (notation = INDEX_TERMS[model.name])
                format(notation, model.text)
              else
                "#{model.name}:#{model.target}[#{model.text}]"
              end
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
