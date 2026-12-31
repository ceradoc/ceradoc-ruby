# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    # Serializer module for converting AsciiDoc models to AsciiDoc text
    module Serializer
      autoload :AdocSerializer, "#{__dir__}/serializer/adoc_serializer"
      autoload :ElementRegistry, "#{__dir__}/serializer/element_registry"
      autoload :FallbackSerializer, "#{__dir__}/serializer/fallback_serializer"
      autoload :Formatter, "#{__dir__}/serializer/formatter"
      autoload :SerializationContext, "#{__dir__}/serializer/serialization_context"
      autoload :Registrations, "#{__dir__}/serializer/registrations"
      autoload :SpacingStrategy, "#{__dir__}/serializer/spacing_strategy"

      class << self
        # Serialize a model to AsciiDoc format
        # @param model [Ceradoc::AsciiDoc::Model::Base, Array, String] Model to serialize
        # @param options [Hash] Serialization options
        # @return [String] AsciiDoc representation
        def serialize(model, options = {})
          AdocSerializer.serialize(model, options)
        end
      end
    end
  end
end

# Set up Serializers module with autoloads
module Ceradoc
  module AsciiDoc
    module Serializer
      module Serializers
        # Autoload core serializers (flat structure)
        autoload :Base, "#{__dir__}/serializer/serializers/base"
        autoload :Admonition, "#{__dir__}/serializer/serializers/admonition"
        autoload :Attribute, "#{__dir__}/serializer/serializers/attribute"
        autoload :AttributeList, "#{__dir__}/serializer/serializers/attribute_list"
        autoload :AttributeListAttribute, "#{__dir__}/serializer/serializers/attribute_list_attribute"
        autoload :Audio, "#{__dir__}/serializer/serializers/audio"
        autoload :Author, "#{__dir__}/serializer/serializers/author"
        autoload :Bibliography, "#{__dir__}/serializer/serializers/bibliography"
        autoload :BibliographyEntry, "#{__dir__}/serializer/serializers/bibliography_entry"
        autoload :Break, "#{__dir__}/serializer/serializers/break"
        autoload :CommentBlock, "#{__dir__}/serializer/serializers/comment_block"
        autoload :CommentLine, "#{__dir__}/serializer/serializers/comment_line"
        autoload :Document, "#{__dir__}/serializer/serializers/document"
        autoload :DocumentAttributes, "#{__dir__}/serializer/serializers/document_attributes"
        autoload :Embed, "#{__dir__}/serializer/serializers/embed"
        autoload :Highlight, "#{__dir__}/serializer/serializers/highlight"
        autoload :Include, "#{__dir__}/serializer/serializers/include"
        autoload :LineBreak, "#{__dir__}/serializer/serializers/line_break"
        autoload :NamedAttribute, "#{__dir__}/serializer/serializers/named_attribute"
        autoload :ReviewerNote, "#{__dir__}/serializer/serializers/reviewer_note"
        autoload :Revision, "#{__dir__}/serializer/serializers/revision"
        autoload :Section, "#{__dir__}/serializer/serializers/section"
        autoload :Tag, "#{__dir__}/serializer/serializers/tag"
        autoload :TableCell, "#{__dir__}/serializer/serializers/table_cell"
        autoload :TableRow, "#{__dir__}/serializer/serializers/table_row"
        autoload :Table, "#{__dir__}/serializer/serializers/table"
        autoload :Term, "#{__dir__}/serializer/serializers/term"
        autoload :TextElement, "#{__dir__}/serializer/serializers/text_element"
        autoload :Title, "#{__dir__}/serializer/serializers/title"
        autoload :Video, "#{__dir__}/serializer/serializers/video"

        # Autoload submodules (each manages its own autoloads)
        autoload :Block, "#{__dir__}/serializer/serializers/block"
        autoload :Image, "#{__dir__}/serializer/serializers/image"
        autoload :Inline, "#{__dir__}/serializer/serializers/inline"
        autoload :List, "#{__dir__}/serializer/serializers/list"
      end
    end
  end
end

# Load registrations last (triggers autoload of all serializers)
Ceradoc::AsciiDoc::Serializer.const_get(:Registrations)
