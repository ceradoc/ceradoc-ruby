# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP CodeAction — one quick fix (#764): the title the editor
      # shows, its kind, the diagnostics it addresses and the
      # WorkspaceEdit that applies it. A lutaml model: the JSON mapping
      # is generated from this declaration; no hand-rolled to_h, ever.
      class CodeAction < Lutaml::Model::Serializable
        attribute :title, :string
        attribute :kind, :string
        attribute :diagnostics, Ceradoc::Lint::Channel::Lsp::Diagnostic,
                  collection: true, default: -> { [] }
        attribute :edit, WorkspaceEdit

        json do
          map :title, to: :title
          map :kind, to: :kind
          map :diagnostics, to: :diagnostics, render_empty: :as_empty
          map :edit, to: :edit
        end
      end
    end
  end
end
