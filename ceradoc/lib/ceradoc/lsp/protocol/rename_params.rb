# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The params of `textDocument/rename` (#764): the document, the
      # position of the anchor (or a reference to it), and the new name.
      # A lutaml model: the JSON mapping is generated from this
      # declaration; no hand-rolled to_h, ever.
      class RenameParams < Lutaml::Model::Serializable
        attribute :text_document, TextDocumentIdentifier
        attribute :position, Ceradoc::Lint::Channel::Lsp::Position
        attribute :new_name, :string

        json do
          map :textDocument, to: :text_document
          map :position, to: :position
          map :newName, to: :new_name
        end
      end
    end
  end
end
