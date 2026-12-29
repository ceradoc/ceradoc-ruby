# frozen_string_literal: true

module Ceradoc
  module CoreModel
    # Individual bibliography entry (reference).
    #
    # Bibliography entries represent single references within a bibliography,
    # with anchor names for citation linking.
    #
    # @!attribute [r] children
    #   @return [Array<CoreModel::TextContent, CoreModel::InlineElement>]
    #     the reference text's typed inline content (emphasis, links, code,
    #     spans, …), the same mixed-content shape other inline-bearing nodes
    #     carry. Empty when the entry was built from `ref_text` alone.
    #
    # @!attribute [r] anchor_name
    #   @return [String, nil] The anchor name for citing this entry (e.g., "ISO712")
    #
    # @!attribute [r] document_id
    #   @return [String, nil] The document identifier (e.g., "ISO 712")
    #
    # @!attribute [r] ref_text
    #   @return [String, nil] The reference text/citation description, flattened
    #     to its rendered text (the inline markup is in `children`)
    #
    # @!attribute [r] url
    #   @return [String, nil] Optional URL for the reference
    #
    # @example Create a bibliography entry
    #   entry = Ceradoc::CoreModel::BibliographyEntry.new(
    #     anchor_name: "ISO712",
    #     document_id: "ISO 712",
    #     ref_text: "Cereals and cereal products. Determination of moisture content."
    #   )
    #
    class BibliographyEntry < Base
      # Heterogeneous inline content — see structural_element.rb for the
      # polymorphic_class marker contract (issue #384).
      attribute :children, Base, collection: true, polymorphic_class: true

      include ChildrenContent

      attribute :anchor_name, :string
      attribute :document_id, :string
      attribute :ref_text, :string
      attribute :url, :string

      # The flattened reference text plays the mixed-content `content`
      # role (ChildrenContent): the plain string wins when every child is
      # plain text, the typed children otherwise.
      def renderable_content
        return ref_text if children.nil? || children.empty?
        return ref_text if ref_text && children.all?(TextContent)

        children
      end

      # Returns a formatted display string combining label and reference text.
      #
      # Uses document_id or anchor_name as the label, falling back to ref_text
      # alone when no label is available.
      #
      # @return [String] formatted citation text
      def display_text
        label = document_id || anchor_name || ''
        ref = ref_text
        ref = flat_text if ref.to_s.empty? && children && !children.empty?
        ref = ref.to_s
        label.empty? ? ref : "#{label}: #{ref}"
      end
    end
  end
end
