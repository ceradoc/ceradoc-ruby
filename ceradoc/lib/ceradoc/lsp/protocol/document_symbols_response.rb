# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The JSON-RPC reply envelope for `textDocument/documentSymbol`
      # (#710): jsonrpc version, the request id, and the DocumentSymbol
      # hierarchy. A lutaml model: the JSON mapping is generated from
      # this declaration; no hand-rolled to_h, ever.
      class DocumentSymbolsResponse < Lutaml::Model::Serializable
        attribute :jsonrpc, :string
        attribute :id, Lutaml::Model::Type::Value
        attribute :result, DocumentSymbol, collection: true

        json do
          map :jsonrpc, to: :jsonrpc
          map :id, to: :id, render_nil: :as_nil
          map :result, to: :result, render_empty: :as_empty
        end
      end
    end
  end
end
