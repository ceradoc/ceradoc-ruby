# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Serializer
      module Serializers
        # Autoload list serializers
        module List
          autoload :Core, "#{__dir__}/list/core"
          autoload :Definition, "#{__dir__}/list/definition"
          autoload :DefinitionItem, "#{__dir__}/list/definition_item"
          autoload :Item, "#{__dir__}/list/item"
          autoload :Ordered, "#{__dir__}/list/ordered"
          autoload :Unordered, "#{__dir__}/list/unordered"
        end
      end
    end
  end
end
