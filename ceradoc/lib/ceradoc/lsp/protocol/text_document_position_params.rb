# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The params of the requests that name one document and one
      # position: `textDocument/definition` and
      # `textDocument/prepareRename` (#764). A lutaml model: the JSON
      # mapping is generated from this declaration; no hand-rolled to_h,
      # ever.
      class TextDocumentPositionParams < Lutaml::Model::Serializable
        attribute :text_document, TextDocumentIdentifier
        attribute :position, Ceradoc::Lint::Channel::Lsp::Position

        json do
          map :textDocument, to: :text_document
          map :position, to: :position
        end
      end
    end
  end
end
