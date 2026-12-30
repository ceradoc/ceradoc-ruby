# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `POST /fmt` response (#765): the canonical document text.
      # A lutaml model: the JSON mapping is generated from this declaration.
      class FmtResponse < Lutaml::Model::Serializable
        attribute :output, :string, required: true, desc: 'Canonical document text'

        json do
          map :output, to: :output
        end
      end
    end
  end
end
