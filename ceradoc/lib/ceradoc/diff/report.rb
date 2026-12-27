# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Diff
    # The result of comparing two documents (#707): the ordered changes.
    # Empty when the documents are semantically equal. A lutaml model —
    # the JSON mapping, loading and equality are generated from the
    # declarations.
    #
    # @example
    #   report = Ceradoc::Diff.compare(old_text, new_text,
    #                                  from_a: :asciidoc, from_b: :asciidoc)
    #   report.changed?                                        # => true
    #   report.changes.each { |change| puts change }
    #   Ceradoc::Diff::Report.from_json(report.to_json) == report # => true
    class Report < Lutaml::Model::Serializable
      attribute :changes, Change, collection: true, default: -> { [] }

      # The collection is always on the wire — an empty diff emits
      # {"changes": []} — so every report, the empty one included, parses
      # back into a Report.
      json do
        map :changes, to: :changes, render_empty: :as_empty
      end

      # @return [Boolean] true when the documents differ semantically
      def changed?
        !changes.empty?
      end

      # @return [Integer] the number of changes
      def size
        changes.size
      end

      # The text-channel document: one line per change.
      #
      # @return [String]
      def to_s
        changes.map(&:to_s).join("\n")
      end
    end
  end
end
