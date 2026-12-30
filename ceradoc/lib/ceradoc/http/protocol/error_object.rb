# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The error object of an HTTP error envelope (#765): the symbolic
      # error code and the human-readable message. A lutaml model: the
      # JSON mapping is generated from this declaration.
      class ErrorObject < Lutaml::Model::Serializable
        attribute :code, :string, required: true,
                                  desc: 'Machine-readable error code (for example invalid_request)'
        attribute :message, :string, required: true,
                                     desc: 'Human-readable explanation of the error'

        json do
          map :code, to: :code
          map :message, to: :message
        end
      end
    end
  end
end
