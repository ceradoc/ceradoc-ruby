# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The params of the requests and notifications that name one
      # document by uri — `didSave`, `didClose`,
      # `textDocument/formatting`, `textDocument/documentSymbol` (#710).
      # A lutaml model: the JSON mapping is generated from this
      # declaration; no hand-rolled to_h, ever.
      class TextDocumentParams < Lutaml::Model::Serializable
        attribute :text_document, TextDocumentIdentifier

        json do
          map :textDocument, to: :text_document
        end
      end
    end
  end
end
