# frozen_string_literal: true

module Ceradoc
  module Selagraph
    module Model
      # `fn boilerplate(only: below|above) -> block { … }` — a declared
      # function: name, typed parameters, the result type and (optionally)
      # a body. `expressions` holds the parsed body expressions in source
      # order; `source` keeps the body text for a body that did not parse
      # and for the no-body signature spelling. `multiline` records whether
      # the body was written as a block, so the serializer writes it back
      # in the same form.
      class FunctionDeclaration < Base
        attribute :name, :string
        attribute :params, FunctionParameter, collection: true
        attribute :result, :string
        attribute :expressions, Expression, collection: true, polymorphic_class: true
        attribute :source, :string
        attribute :multiline, :boolean

        # Whether this declaration carries a body (`{ … }`), as opposed to
        # a signature-only declaration.
        def body?
          !source.nil?
        end
      end
    end
  end
end
