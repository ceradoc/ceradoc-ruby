# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP TextDocumentIdentifier — the document a request is about
      # (#710). A lutaml model: the JSON mapping is generated from this
      # declaration; no hand-rolled to_h, ever.
      class TextDocumentIdentifier < Lutaml::Model::Serializable
        attribute :uri, :string

        json do
          map :uri, to: :uri
        end
      end
    end
  end
end
