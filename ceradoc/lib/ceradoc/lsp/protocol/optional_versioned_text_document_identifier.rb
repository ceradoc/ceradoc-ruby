# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP OptionalVersionedTextDocumentIdentifier (#764): the document
      # an edit is for, with the version the edit was computed against —
      # null when the document is not open in the editor. A lutaml
      # model: the JSON mapping is generated from this declaration; no
      # hand-rolled to_h, ever.
      class OptionalVersionedTextDocumentIdentifier < Lutaml::Model::Serializable
        attribute :uri, :string
        attribute :version, :integer

        json do
          map :uri, to: :uri
          map :version, to: :version, render_nil: :as_nil
        end
      end
    end
  end
end
