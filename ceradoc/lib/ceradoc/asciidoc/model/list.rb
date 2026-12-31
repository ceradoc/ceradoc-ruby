# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Model
      # Namespace for all AsciiDoc list types and their items.
      #
      # List Architecture:
      #   - List::Base - Universal list attributes (id, attrs)
      #   - List::Nestable - Marker class for lists nestable inside Item
      #   - List::Core - Ordered/unordered list base (marker, prefix, ol_count)
      #   - List::Ordered - Numbered lists (1., 2., 3., etc.)
      #   - List::Unordered - Bulleted lists (*, **, etc.)
      #   - List::Definition - Labeled/definition lists (term:: definition)
      #   - List::Item - Item for ordered/unordered lists
      #   - List::DefinitionItem - Item for definition lists
      #
      module List
        # Autoload list types lazily
        autoload :Base, "#{__dir__}/list/base"
        autoload :Core, "#{__dir__}/list/core"
        autoload :Nestable, "#{__dir__}/list/nestable"
        autoload :Ordered, "#{__dir__}/list/ordered"
        autoload :Unordered, "#{__dir__}/list/unordered"
        autoload :Definition, "#{__dir__}/list/definition"
        autoload :Item, "#{__dir__}/list/item"
        autoload :DefinitionItem, "#{__dir__}/list/definition_item"
      end
    end
  end
end
