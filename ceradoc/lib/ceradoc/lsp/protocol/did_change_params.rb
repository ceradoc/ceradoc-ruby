# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The params of `textDocument/didChange` (#710): which document,
      # its new version, and the content changes (the last of which is
      # the whole new text under full-document sync). A lutaml model:
      # the JSON mapping is generated from this declaration; no
      # hand-rolled to_h, ever.
      class DidChangeParams < Lutaml::Model::Serializable
        attribute :text_document, VersionedTextDocumentIdentifier
        attribute :content_changes, TextDocumentContentChangeEvent,
                  collection: true, default: -> { [] }

        json do
          map :textDocument, to: :text_document
          map :contentChanges, to: :content_changes, render_empty: :as_empty
        end
      end
    end
  end
end
