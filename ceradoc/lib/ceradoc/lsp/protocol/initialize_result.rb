# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP InitializeResult — the capabilities and the server identity
      # (`initialize` reply, #710). A lutaml model: the JSON mapping is
      # generated from this declaration; no hand-rolled to_h, ever.
      class InitializeResult < Lutaml::Model::Serializable
        attribute :capabilities, ServerCapabilities
        attribute :server_info, ServerInfo

        json do
          map :capabilities, to: :capabilities
          map :serverInfo, to: :server_info
        end
      end
    end
  end
end
