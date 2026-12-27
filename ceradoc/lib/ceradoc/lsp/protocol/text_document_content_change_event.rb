# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP TextDocumentContentChangeEvent under full-document sync
      # (#710): the complete new text. A lutaml model: the JSON mapping
      # is generated from this declaration; no hand-rolled to_h, ever.
      class TextDocumentContentChangeEvent < Lutaml::Model::Serializable
        attribute :text, :string

        json do
          map :text, to: :text
        end
      end
    end
  end
end
