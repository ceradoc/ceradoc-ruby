# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Serializer
      module Serializers
        class TableRow < Base
          def to_adoc(model, _options = {})
            @model = model
            # Cells stay on one line so the first row keeps its cell count
            # (and hence the table's column count) when the table is parsed
            # again; an AsciiDoc-style cell's own content still starts on
            # the following line (ceradoc/ceradoc-rs#77).
            delim = ' '
            result = "#{@model.columns.map(&:to_adoc).join(delim)}\n"

            # Add extra newline for header or asciidoc rows
            result += "\n" if @model.header || @model.asciidoc?
            result
          end
        end
      end

      # Self-register this serializer
      ElementRegistry.register(Ceradoc::AsciiDoc::Model::TableRow, Serializers::TableRow)
    end
  end
end
