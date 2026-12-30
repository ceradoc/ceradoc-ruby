# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP WorkspaceEdit (#764), carried as typed `documentChanges` —
      # one TextDocumentEdit per document an edit touches. A lutaml
      # model: the JSON mapping is generated from this declaration; no
      # hand-rolled to_h, ever.
      class WorkspaceEdit < Lutaml::Model::Serializable
        attribute :document_changes, TextDocumentEdit,
                  collection: true, default: -> { [] }

        json do
          map :documentChanges, to: :document_changes, render_empty: :as_empty
        end
      end
    end
  end
end
