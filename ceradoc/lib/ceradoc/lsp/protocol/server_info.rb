# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP ServerInfo — the name and version the client shows in its
      # server picker (#710). A lutaml model: the JSON mapping is
      # generated from this declaration; no hand-rolled to_h, ever.
      class ServerInfo < Lutaml::Model::Serializable
        attribute :name, :string
        attribute :version, :string

        json do
          map :name, to: :name
          map :version, to: :version
        end
      end
    end
  end
end
