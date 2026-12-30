# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The params of `textDocument/references` (#764): the document,
      # the position, and the client's reference context. A lutaml
      # model: the JSON mapping is generated from this declaration; no
      # hand-rolled to_h, ever.
      class ReferencesParams < Lutaml::Model::Serializable
        attribute :text_document, TextDocumentIdentifier
        attribute :position, Ceradoc::Lint::Channel::Lsp::Position
        attribute :context, ReferenceContext

        json do
          map :textDocument, to: :text_document
          map :position, to: :position
          map :context, to: :context
        end
      end
    end
  end
end
