# frozen_string_literal: true

module Ceradoc
  module Html
    module Drop
      class ListItemDrop < Base
        def content
          text = @model.content
          return content_to_liquid(text) if text && !text.to_s.empty?

          children_to_liquid(@model.children)
        end

        def nested_list
          child = @model.nested_list
          DropFactory.create(child) if child
        end
      end

      ListItemDrop.for_model CoreModel::ListItem
    end
  end
end
