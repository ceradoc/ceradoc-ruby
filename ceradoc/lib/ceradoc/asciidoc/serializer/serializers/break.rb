# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Serializer
      module Serializers
        class Break < Base
          def to_adoc(_model, _options = {})
            "\n* * *\n"
          end
        end

        class PageBreak < Base
          def to_adoc(_model, _options = {})
            "\n<<<\n"
          end
        end
      end

      # Self-register these serializers
      ElementRegistry.register(Ceradoc::AsciiDoc::Model::Break::ThematicBreak, Serializers::Break)
      ElementRegistry.register(Ceradoc::AsciiDoc::Model::Break::PageBreak, Serializers::PageBreak)
    end
  end
end
