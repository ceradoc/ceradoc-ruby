# frozen_string_literal: true

module Ceradoc
  module Diff
    # Walks two CoreModel trees and records their differences (#707).
    #
    # The comparison is structural: each container's children are aligned
    # by {Alignment} (LCS over the cheap key), aligned pairs recurse, and a
    # pair that differs in its own attributes — or has no aligned child —
    # becomes one {Change} at its path. "Changed" is the element's own
    # declared attributes compared with the CoreModel's generated equality
    # (lutaml), minus the volatile source line, so a reformatted document
    # has no changes and a renamed section title is one change at the
    # section path.
    class Comparator
      # Bookkeeping attributes, not meaning: a reformat moves source lines
      # without changing the document, and explicit_id records whether the
      # authored source spelled an anchor for an id that serialization emits
      # either way.
      VOLATILE = %i[source_line explicit_id].freeze

      # Compare two CoreModel documents.
      #
      # @param old_document [CoreModel::Base]
      # @param new_document [CoreModel::Base]
      # @return [Ceradoc::Diff::Report]
      def compare(old_document, new_document)
        changes = []
        compare_roots(old_document, new_document, changes)
        Report.new(changes: changes)
      end

      # The cheap alignment key of a container child: its class, its text
      # (title, display text, else its children's text) and the number of
      # its container children. Two elements with the same key are "the
      # same element" to the LCS.
      #
      # @param element [CoreModel::Base]
      # @return [String]
      def self.key(element)
        "#{element.class}|#{Summary.call(element)}|#{Slots.children(element).length}"
      end

      private

      def compare_roots(old_root, new_root, changes)
        return if old_root.nil? && new_root.nil?

        if old_root.nil?
          changes << addition(new_root, Query.element_name(new_root))
        elsif new_root.nil?
          changes << removal(old_root, Query.element_name(old_root))
        elsif old_root.class != new_root.class
          compare_root_classes(old_root, new_root, changes)
        else
          compare_root_pair(old_root, new_root, changes)
        end
      end

      # The root's own attributes (document title, metadata) sit at the
      # root's name; its children start at the first segment.
      def compare_root_pair(old_root, new_root, changes)
        changes << changed(Query.element_name(old_root), old_root, new_root) unless own_equal?(old_root, new_root)
        compare_children(old_root, new_root, Path.new, changes)
      end

      def compare_root_classes(old_root, new_root, changes)
        changes << removal(old_root, Query.element_name(old_root))
        changes << addition(new_root, Query.element_name(new_root))
      end

      def compare_pair(old_element, new_element, path, changes)
        changes << changed(path.to_s, old_element, new_element) unless own_equal?(old_element, new_element)
        compare_children(old_element, new_element, path, changes)
      end

      def compare_children(old_parent, new_parent, path, changes)
        old_children = Slots.children(old_parent)
        new_children = Slots.children(new_parent)
        return if old_children.empty? && new_children.empty?

        alignment = Alignment.new(old_children, new_children)
        pending_removed = alignment.removed.dup

        new_children.each_with_index do |new_child, new_index|
          match = alignment.matches[new_index]
          if match.nil?
            changes << addition(new_child, child_path(new_children, new_index, path))
            next
          end

          kind, old_index = match
          old_child = old_children[old_index]
          flush_removed(old_children, pending_removed, old_index, path, changes)
          visit_match(kind, old_child, new_child, old_children, old_index, new_children, new_index,
                      path, changes)
        end

        flush_removed(old_children, pending_removed, old_children.length, path, changes)
      end

      def visit_match(kind, old_child, new_child, old_children, old_index, new_children, new_index,
                      path, changes)
        next_path = child_path(new_children, new_index, path)
        changes << move(old_child, child_path(old_children, old_index, path), new_child, next_path) if kind == :moved
        compare_pair(old_child, new_child, next_path, changes)
      end

      # Removals before the matched old child are emitted at their old
      # positions so the report reads in document order.
      def flush_removed(old_children, pending_removed, limit, path, changes)
        pending_removed.select { |index| index < limit }.each do |index|
          changes << removal(old_children[index], child_path(old_children, index, path))
          pending_removed.delete(index)
        end
      end

      def child_path(siblings, index, parent_path)
        name, ordinal = Path.segment(siblings, index)
        parent_path.child(name, ordinal)
      end

      # The element's own attribute names: every declared attribute except
      # the volatile source line and the container slots the comparator
      # descends. Mixed `children` is kept (its inline content only).
      def own_attribute_names(element)
        slots = Slots.slot_attributes(element)
        element.class.attributes.each_key.reject do |name|
          VOLATILE.include?(name) || slots.include?(name)
        end
      end

      def own_value(element, name)
        name == :children ? Slots.inline_children(element) : element.public_send(name)
      end

      def own_equal?(old_element, new_element)
        return false unless old_element.instance_of?(new_element.class)

        own_attribute_names(old_element).all? do |name|
          value_equal?(own_value(old_element, name), own_value(new_element, name))
        end
      end

      # Semantic equality of an attribute value: CoreModel nodes compare
      # by their own attributes recursively, with the volatile source line
      # excluded at every depth.
      def value_equal?(left, right)
        case left
        when CoreModel::Base
          right.is_a?(left.class) && own_equal?(left, right)
        when Array
          right.is_a?(Array) && left.length == right.length &&
            left.zip(right).all? { |l, r| value_equal?(l, r) }
        else
          left == right
        end
      end

      def changed(path, old_element, new_element)
        Change.new(path: path, kind: 'changed', element_class: class_name(old_element),
                   before: Summary.call(old_element), after: Summary.call(new_element))
      end

      def addition(element, path)
        Change.new(path: path.to_s, kind: 'added', element_class: class_name(element),
                   after: Summary.call(element))
      end

      def removal(element, path)
        Change.new(path: path.to_s, kind: 'removed', element_class: class_name(element),
                   before: Summary.call(element))
      end

      def move(old_element, from_path, new_element, to_path)
        Change.new(path: to_path.to_s, kind: 'moved', element_class: class_name(old_element),
                   before: Summary.call(old_element), after: Summary.call(new_element),
                   from_path: from_path.to_s)
      end

      def class_name(element)
        CoreModel.demodulized_name(element.class)
      end
    end
  end
end
