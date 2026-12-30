# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP Location — a document uri and a range in it (#764): where
      # `textDocument/definition` and `textDocument/references` point.
      # A lutaml model: the JSON mapping is generated from this
      # declaration; no hand-rolled to_h, ever.
      class Location < Lutaml::Model::Serializable
        attribute :uri, :string
        attribute :range, Ceradoc::Lint::Channel::Lsp::PositionRange

        json do
          map :uri, to: :uri
          map :range, to: :range
        end
      end
    end
  end
end
