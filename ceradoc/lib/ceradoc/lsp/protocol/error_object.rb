# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The JSON-RPC error object (#710): the numeric error code and its
      # message. A lutaml model: the JSON mapping is generated from this
      # declaration; no hand-rolled to_h, ever.
      class ErrorObject < Lutaml::Model::Serializable
        attribute :code, :integer
        attribute :message, :string

        json do
          map :code, to: :code
          map :message, to: :message
        end
      end
    end
  end
end
