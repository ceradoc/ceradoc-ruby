# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `POST /diff` request body (#765): two documents and their
      # formats — `ceradoc diff` at the CoreModel level. Both sides may be
      # in different formats.
      # A lutaml model: the JSON mapping is generated from this declaration.
      class DiffRequest < Lutaml::Model::Serializable
        attribute :a, :string, required: true,
                               desc: 'Old document text'
        attribute :b, :string, required: true,
                               desc: 'New document text'
        attribute :from_a, :string, required: true,
                                    desc: 'Format of the old document (asciidoc, markdown, ...)'
        attribute :from_b, :string, required: true,
                                    desc: 'Format of the new document (asciidoc, markdown, ...)'

        json do
          map :a, to: :a
          map :b, to: :b
          map :from_a, to: :from_a
          map :from_b, to: :from_b
        end
      end
    end
  end
end
