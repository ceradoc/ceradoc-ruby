# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    # One open document in the server's buffer (#710): the URI, the
    # client's language id, the version and the current text — the same
    # shape the `textDocument/didOpen` notification's `textDocument`
    # carries (LSP TextDocumentItem), so the store holds the params
    # model itself. A lutaml model: the JSON mapping is generated from
    # this declaration; no hand-rolled to_h, ever.
    class Document < Lutaml::Model::Serializable
      attribute :uri, :string
      attribute :language_id, :string
      attribute :version, :integer
      attribute :text, :string

      json do
        map :uri, to: :uri
        map :languageId, to: :language_id
        map :version, to: :version
        map :text, to: :text
      end
    end
  end
end
