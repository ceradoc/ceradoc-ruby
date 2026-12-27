# frozen_string_literal: true

module Ceradoc
  module Diff
    # Aligns two sibling sequences of the same parent (#707).
    #
    #  1. An LCS over the cheap keys (class + text) aligns the equal-in-key
    #     pairs (`:same`).
    #  2. An identical key left unmatched on both sides is the same element
    #     reordered (`:moved`).
    #  3. The remaining pairs of the same class, in order, are `:changed`
    #     candidates.
    #  4. What is left is removed (old) or added (new).
    class Alignment
      # new index => [kind, old index]; kind is :same, :moved or :changed
      attr_reader :matches

      # old indexes that pair with nothing, in old order
      attr_reader :removed

      # @param old_children [Array<CoreModel::Base>]
      # @param new_children [Array<CoreModel::Base>]
      def initialize(old_children, new_children)
        @matches = {}
        @removed = []
        align(old_children, new_children)
      end

      private

      def align(old_children, new_children)
        old_keys = old_children.map { |child| Comparator.key(child) }
        new_keys = new_children.map { |child| Comparator.key(child) }

        free_old = align_by_key(old_keys, new_keys)
        free_new = (0...new_children.length).reject { |index| @matches.key?(index) }

        free_new = align_moves(free_old, free_new, old_keys, new_keys)
        free_old = align_changes(old_children, new_children, free_old, free_new)
        @removed = free_old
      end

      # Step 1: the LCS over the keys. Returns the old indexes left free.
      def align_by_key(old_keys, new_keys)
        matched_old = {}
        Lcs.pairs(old_keys, new_keys).each do |old_index, new_index|
          @matches[new_index] = [:same, old_index]
          matched_old[old_index] = true
        end
        (0...old_keys.length).reject { |index| matched_old[index] }
      end

      # Step 2: identical keys out of order. Returns the new indexes still free.
      def align_moves(free_old, free_new, old_keys, new_keys)
        free_new.reject do |new_index|
          old_index = free_old.find { |candidate| old_keys[candidate] == new_keys[new_index] }
          next false unless old_index

          @matches[new_index] = [:moved, old_index]
          free_old.delete(old_index)
          true
        end
      end

      # Step 3: same-class pairs in order. Returns the old indexes still free.
      def align_changes(old_children, new_children, free_old, free_new)
        free_new.each do |new_index|
          old_index = free_old.find do |candidate|
            old_children[candidate].instance_of?(new_children[new_index].class)
          end
          next unless old_index

          @matches[new_index] = [:changed, old_index]
          free_old.delete(old_index)
        end
        free_old
      end
    end
  end
end
