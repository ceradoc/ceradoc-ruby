# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The JSON-RPC error reply envelope (#710): jsonrpc version, the
      # request id (null when the request could not be read), and the
      # error object. A lutaml model: the JSON mapping is generated from
      # this declaration; no hand-rolled to_h, ever.
      class ErrorResponse < Lutaml::Model::Serializable
        attribute :jsonrpc, :string
        attribute :id, Lutaml::Model::Type::Value
        attribute :error, ErrorObject

        json do
          map :jsonrpc, to: :jsonrpc
          map :id, to: :id, render_nil: :as_nil
          map :error, to: :error
        end
      end
    end
  end
end
