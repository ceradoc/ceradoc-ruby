# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # One row of the format capability table (#765): the format name and
      # whether it can be parsed and serialized. A lutaml model: the JSON
      # mapping is generated from this declaration.
      class FormatCapability < Lutaml::Model::Serializable
        attribute :name, :string, required: true, desc: 'Format name'
        attribute :parse, :boolean, required: true, desc: 'This format can be read'
        attribute :serialize, :boolean, required: true, desc: 'This format can be written'

        json do
          map :name, to: :name
          map :parse, to: :parse
          map :serialize, to: :serialize
        end
      end
    end
  end
end
