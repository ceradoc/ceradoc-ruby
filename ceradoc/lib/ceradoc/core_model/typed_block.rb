# frozen_string_literal: true

module Ceradoc
  module CoreModel
    # One entry of a typed block: `key: value`, a braced group `key { … }`
    # or a map-valued field `key: { … }` (+map_value+ true). Nested entries
    # keep their authored order, repetitions included.
    class TypedEntry < Base
      attribute :key, :string
      attribute :value, :string
      attribute :map_value, :boolean
      attribute :entries, TypedEntry, collection: true

      private

      def comparable_attributes
        super + %i[key value map_value entries]
      end
    end

    # One raw body line of a typed block (prose, table row, code or formula
    # text, or a blank separator line).
    class TypedLine < Base
      attribute :text, :string

      def flat_text
        text.to_s
      end

      def display_text
        flat_text
      end

      private

      def comparable_attributes
        super + %i[text]
      end
    end

    # A typed block of a model fill-in document: the block spelling
    # `{ type: …, fields, body }` and its one-line form `{ type: …, fields }`.
    # The CoreModel hub node keeps the declared type, the entry tree and the
    # ordered body run (raw lines as {TypedLine}, nested typed blocks as
    # nested {TypedBlock}s), so the construct reaches JSON/YAML/Mirror
    # projections without re-parsing the source syntax and survives the
    # CoreModel round trip.
    class TypedBlock < Block
      attribute :type_name, :string
      attribute :entries, TypedEntry, collection: true
      attribute :body, Base, collection: true, polymorphic_class: true

      # The typed body run is the block's content; let renderers and flat-text
      # consumers see it instead of an empty generic block.
      def renderable_content
        return body if Array(body).any?

        super
      end

      private

      def comparable_attributes
        super + %i[type_name entries body]
      end
    end

    # A typed inline node `{ type: … | … }` with no dedicated semantic
    # CoreModel class. Known typed nodes lift to their semantic CoreModel
    # element (footnote → FootnoteElement/FootnoteReference, math formula →
    # StemElement); any other type keeps its type name, fields and content.
    class TypedInline < InlineElement
      attribute :type_name, :string
      attribute :fields, TypedEntry, collection: true

      def self.format_type
        'typed'
      end

      private

      def comparable_attributes
        super + %i[type_name fields]
      end
    end
  end
end
