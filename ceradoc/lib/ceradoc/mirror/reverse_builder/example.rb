# frozen_string_literal: true

module Ceradoc
  module Mirror
    module ReverseBuilder
      class Example < Base
        def build(node)
          CoreModel::ExampleBlock.new(
            title: node.attrs&.title,
            id: node.attrs&.id,
            document_profile: node.attrs&.document_profile,
            children: build_content(node)
          )
        end
      end
    end
  end
end
