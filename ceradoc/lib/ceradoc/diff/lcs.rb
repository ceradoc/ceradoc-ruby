# frozen_string_literal: true

module Ceradoc
  module Diff
    # Longest-common-subsequence alignment of two key sequences (#707):
    # one longest common subsequence as index pairs, in order.
    module Lcs
      module_function

      # @param left [Array<String>] keys of the old sequence
      # @param right [Array<String>] keys of the new sequence
      # @return [Array<Array(Integer, Integer)>] matched [left, right]
      #   index pairs, increasing in both
      def pairs(left, right)
        return [] if left.empty? || right.empty?

        backtrack(left, right, lengths(left, right))
      end

      # lengths[i][j] is the LCS length of left[i..] and right[j..].
      def lengths(left, right)
        table = Array.new(left.length + 1) { Array.new(right.length + 1, 0) }
        (left.length - 1).downto(0) do |i|
          (right.length - 1).downto(0) do |j|
            table[i][j] = if left[i] == right[j]
                            table[i + 1][j + 1] + 1
                          else
                            [table[i + 1][j], table[i][j + 1]].max
                          end
          end
        end
        table
      end

      def backtrack(left, right, table)
        pairs = []
        i = 0
        j = 0
        while i < left.length && j < right.length
          if left[i] == right[j]
            pairs << [i, j]
            i += 1
            j += 1
          elsif table[i + 1][j] >= table[i][j + 1]
            i += 1
          else
            j += 1
          end
        end
        pairs
      end
    end
  end
end
