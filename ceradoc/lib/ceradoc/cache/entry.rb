# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  class Cache
    # One cache entry (#763): the converted text plus the metadata record
    # (key, formats, created). A lutaml model — the JSON mapping,
    # loading and equality are generated from the declarations; no
    # hand-rolled to_json/from_json.
    class Entry < Lutaml::Model::Serializable
      attribute :key, :string
      attribute :source_format, :string
      attribute :target_format, :string
      attribute :created, :string
      attribute :content, :string

      json do
        map :key, to: :key
        map :source_format, to: :source_format
        map :target_format, to: :target_format
        map :created, to: :created
        map :content, to: :content
      end
    end
  end
end
