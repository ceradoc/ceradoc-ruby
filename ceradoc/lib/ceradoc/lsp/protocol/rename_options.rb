# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP RenameOptions (#764): the server advertises `prepareRename`.
      # A lutaml model: the JSON mapping is generated from this
      # declaration; no hand-rolled to_h, ever.
      class RenameOptions < Lutaml::Model::Serializable
        attribute :prepare_provider, :boolean

        json do
          map :prepareProvider, to: :prepare_provider
        end
      end
    end
  end
end
