# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `POST /convert` response (#765): the converted document text.
      # A lutaml model: the JSON mapping is generated from this declaration.
      class ConvertResponse < Lutaml::Model::Serializable
        attribute :output, :string, required: true, desc: 'Converted document text'

        json do
          map :output, to: :output
        end
      end
    end
  end
end
