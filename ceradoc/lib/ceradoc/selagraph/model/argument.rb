# frozen_string_literal: true

module Ceradoc
  module Selagraph
    module Model
      # One argument of a method call / term constructor / review
      # annotation. `name: value` and `name = value` fill +name+ and
      # +value+; `name { … }` fills +body+; a positional argument fills
      # +value+ only. In an interpretive document +evaluated+ carries the
      # value the argument evaluated to while +value+ keeps the source
      # spelling the serializer writes back.
      class Argument < Base
        attribute :name, :string
        attribute :value, :string
        attribute :evaluated, :string
        attribute :body, Base, collection: true, polymorphic_class: true
      end
    end
  end
end
