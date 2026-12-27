# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The params of `textDocument/didOpen` (#710): the opened document
      # — the LSP TextDocumentItem, which is {Ceradoc::Lsp::Document}
      # itself. A lutaml model: the JSON mapping is generated from this
      # declaration; no hand-rolled to_h, ever.
      class DidOpenParams < Lutaml::Model::Serializable
        attribute :text_document, Ceradoc::Lsp::Document

        json do
          map :textDocument, to: :text_document
        end
      end
    end
  end
end
