# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Serializer
      module Serializers
        class BibliographyEntry < Base
          def to_adoc(model, _options = {})
            text = serialize_text(model)
            adoc = "* [[[#{model.anchor_name}"
            adoc << ",#{model.document_id}" if model.document_id
            adoc << ']]]'
            unless text.empty?
              adoc << ', '
              adoc << text
            end
            adoc << (model.line_break || "\n")
            adoc
          end

          private

          # The structured inline runs carry the markup (#750); ref_text
          # stays the flattened fallback for entries built without them.
          def serialize_text(model)
            content = model.content
            text = if content && !(content.is_a?(Array) && content.empty?)
                     serialize_children(content)
                   elsif model.ref_text
                     serialize_children(model.ref_text)
                   end
            text.to_s
          end
        end
      end

      # Self-register this serializer
      ElementRegistry.register(Ceradoc::AsciiDoc::Model::BibliographyEntry, Serializers::BibliographyEntry)
    end
  end
end
