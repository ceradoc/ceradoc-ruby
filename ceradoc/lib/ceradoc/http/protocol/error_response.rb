# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The JSON error envelope every failed request answers with (#765):
      # {error: {code, message}}. A lutaml model: the JSON mapping is
      # generated from this declaration.
      class ErrorResponse < Lutaml::Model::Serializable
        attribute :error, ErrorObject, required: true

        json do
          map :error, to: :error
        end
      end
    end
  end
end
