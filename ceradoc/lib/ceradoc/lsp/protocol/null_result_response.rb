# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The JSON-RPC reply envelope for a method whose result is the
      # literal null (`shutdown`, #710): jsonrpc version, the request id,
      # and `"result": null`. A lutaml model: the JSON mapping is
      # generated from this declaration; no hand-rolled to_h, ever.
      class NullResultResponse < Lutaml::Model::Serializable
        attribute :jsonrpc, :string
        attribute :id, Lutaml::Model::Type::Value
        attribute :result, Lutaml::Model::Type::Value

        json do
          map :jsonrpc, to: :jsonrpc
          map :id, to: :id, render_nil: :as_nil
          map :result, to: :result, render_nil: :as_nil
        end
      end
    end
  end
end
