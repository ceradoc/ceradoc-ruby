# frozen_string_literal: true

module Ceradoc
  module Selagraph
    module Model
      # Edition 5 typed brace block (`ceradoc-ruby#781`):
      #
      #   {
      #   type: admonition
      #   kind: note
      #
      #   body prose
      #   }
      #
      # +type_name+ is the leading `type:` entry; +entries+ is every remaining
      # top-level entry in source order (fields, braced groups and map-valued
      # fields alike); +body+ is the ordered body run — raw lines as {Text}
      # and nested blocks as nested {TypedBlock}s. The one-line spelling
      # `{ type: image, path: "…" }` is the same node with its head fields as
      # +entries+ and an empty body.
      class TypedBlock < Base
        attribute :type_name, :string
        attribute :entries, ConfigEntry, collection: true
        attribute :body, Base, collection: true, polymorphic_class: true
      end
    end
  end
end
