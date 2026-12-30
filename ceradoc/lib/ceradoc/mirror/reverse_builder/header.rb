# frozen_string_literal: true

module Ceradoc
  module Mirror
    module ReverseBuilder
      class Header < Base
        def build(node)
          attrs = node.attrs
          title = attrs&.title
          CoreModel::HeaderElement.new(
            id: attrs&.id,
            title: title,
            level: attrs&.level,
            content: title,
            title_children: title_children_for(title),
            children: build_content(node)
          )
        end
      end
    end
  end
end
