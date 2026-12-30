# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP PrepareRenameResult — the range the rename will replace and
      # the current anchor name as the placeholder (#764). A lutaml
      # model: the JSON mapping is generated from this declaration; no
      # hand-rolled to_h, ever.
      class PrepareRenameResult < Lutaml::Model::Serializable
        attribute :range, Ceradoc::Lint::Channel::Lsp::PositionRange
        attribute :placeholder, :string

        json do
          map :range, to: :range
          map :placeholder, to: :placeholder
        end
      end
    end
  end
end
