# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP TextDocumentEdit — the edits for one document in a
      # WorkspaceEdit (#764). A lutaml model: the JSON mapping is
      # generated from this declaration; no hand-rolled to_h, ever.
      class TextDocumentEdit < Lutaml::Model::Serializable
        attribute :text_document, OptionalVersionedTextDocumentIdentifier
        attribute :edits, TextEdit, collection: true, default: -> { [] }

        json do
          map :textDocument, to: :text_document
          map :edits, to: :edits, render_empty: :as_empty
        end
      end
    end
  end
end
