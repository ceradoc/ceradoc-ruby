# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP DocumentSymbol — one section of the outline (#710): the name,
      # the SymbolKind number, the full range of the section, the
      # heading's selection range, and the nested subsections. A lutaml
      # model: the JSON mapping is generated from this declaration; no
      # hand-rolled to_h, ever.
      class DocumentSymbol < Lutaml::Model::Serializable
        attribute :name, :string
        attribute :kind, :integer
        attribute :range, Ceradoc::Lint::Channel::Lsp::PositionRange
        attribute :selection_range, Ceradoc::Lint::Channel::Lsp::PositionRange
        attribute :children, DocumentSymbol, collection: true

        json do
          map :name, to: :name
          map :kind, to: :kind
          map :range, to: :range
          map :selectionRange, to: :selection_range
          map :children, to: :children
        end
      end
    end
  end
end
