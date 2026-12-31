# frozen_string_literal: true

module Ceradoc
  module Mirror
    module Handlers
      # A model fill-in typed block (CoreModel::TypedBlock, ceradoc-ruby#781):
      # projects to a generic block whose attrs name its declared type and
      # its document-profile label, with its prose body lines as paragraphs.
      module TypedBlock
        def self.call(element, context:)
          Node::GenericBlock.new(
            attrs: Node::GenericBlock::Attrs.new(
              id: element.id,
              title: element.title,
              semantic_type: element.type_name,
              document_profile: element.document_profile
            ),
            content: paragraphs(element, context)
          )
        end

        def self.paragraphs(element, context)
          groups = []
          current = []
          Array(element.body).each do |item|
            next unless item.is_a?(CoreModel::TypedLine)

            text = item.text.to_s
            if text.strip.empty?
              groups << current unless current.empty?
              current = []
            else
              current << text
            end
          end
          groups << current unless current.empty?
          groups.map do |lines|
            Node::Paragraph.new(content: [context.text_node(lines.join("\n"))])
          end
        end
      end
    end
  end
end
