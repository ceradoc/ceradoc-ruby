# frozen_string_literal: true

module Ceradoc
  module Mirror
    module ReverseBuilder
      # All JS SECTION_TYPES reverse to a generic SectionElement. Style
      # information lives in the original AsciiDoc and is preserved only
      # on the forward side; the reverse side collapses them.
      class Section < Base
        def build(node)
          attrs = node.attrs
          title = attrs&.title
          CoreModel::SectionElement.new(
            title: title,
            level: attrs&.level,
            id: attrs&.id,
            document_profile: attrs&.document_profile,
            title_children: title_children_for(title),
            children: build_content(node)
          )
        end
      end
    end
  end
end
