# frozen_string_literal: true

module Ceradoc
  module Mirror
    module ReverseBuilder
      class Admonition < Base
        def build(node)
          attrs = node.attrs
          children = build_inline_children(node)
          CoreModel::AnnotationBlock.new(
            annotation_type: attrs&.admonition_type,
            annotation_label: attrs&.label,
            id: attrs&.id,
            title: attrs&.title,
            document_profile: attrs&.document_profile,
            # The forward parse carries both shapes on an admonition:
            # structured children next to the flattened content string.
            content: children.map(&:display_text).join,
            children: children
          )
        end
      end
    end
  end
end
