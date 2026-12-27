# frozen_string_literal: true

module Ceradoc
  module Diff
    # The child collections the comparator descends, in document order.
    #
    # CoreModel carries children in three shapes — structural children,
    # list items, table rows and cells — and mixed content additionally
    # holds inline nodes (TextContent and InlineElement). Only container
    # children are aligned and recursed into: inline content is compared
    # as part of its parent's own attributes, so a changed paragraph is
    # one `changed` at the paragraph path, not a change per text run.
    module Slots
      # Attribute names that are whole container slots — the comparator
      # descends them instead of comparing them as own attributes.
      SLOT_ATTRIBUTES = {
        CoreModel::Table => %i[rows].freeze,
        CoreModel::TableRow => %i[cells].freeze,
        CoreModel::ListBlock => %i[items].freeze,
        CoreModel::ListItem => %i[nested_list].freeze
      }.freeze

      module_function

      # The container children of +element+, in order: a table's rows,
      # a row's cells, a list's items, a list item's attached blocks and
      # nested list, any other children-bearing element's block children.
      #
      # @param element [CoreModel::Base]
      # @return [Array<CoreModel::Base>]
      def children(element)
        case element
        when CoreModel::Table then Array(element.rows)
        when CoreModel::TableRow then Array(element.cells)
        when CoreModel::ListBlock then Array(element.items)
        when CoreModel::ListItem then block_children(element) + [element.nested_list].compact
        when CoreModel::StructuralElement, CoreModel::HasChildren then block_children(element)
        else []
        end
      end

      # The inline children of +element+ — the part of a mixed `children`
      # collection that is compared as an own attribute.
      #
      # @param element [CoreModel::Base]
      # @return [Array<CoreModel::Base>]
      def inline_children(element)
        return [] unless element.is_a?(CoreModel::HasChildren)

        Array(element.children).select { |child| inline?(child) }
      end

      # @return [Boolean] true for nodes that are text or inline markup
      def inline?(child)
        child.is_a?(CoreModel::TextContent) || child.is_a?(CoreModel::InlineElement)
      end

      # The attributes of +element+'s class the comparator handles as a
      # whole container slot.
      #
      # @param element [CoreModel::Base]
      # @return [Array<Symbol>]
      def slot_attributes(element)
        SLOT_ATTRIBUTES.each do |klass, names|
          return names if element.is_a?(klass)
        end

        []
      end

      def block_children(element)
        Array(element.children).reject { |child| inline?(child) }
      end
    end
  end
end
