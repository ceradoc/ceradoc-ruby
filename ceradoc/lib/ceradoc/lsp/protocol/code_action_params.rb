# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The params of `textDocument/codeAction` (#764): the document,
      # the requested range, and the context naming the diagnostics. A
      # lutaml model: the JSON mapping is generated from this
      # declaration; no hand-rolled to_h, ever.
      class CodeActionParams < Lutaml::Model::Serializable
        attribute :text_document, TextDocumentIdentifier
        attribute :range, Ceradoc::Lint::Channel::Lsp::PositionRange
        attribute :context, CodeActionContext

        json do
          map :textDocument, to: :text_document
          map :range, to: :range
          map :context, to: :context
        end
      end
    end
  end
end
