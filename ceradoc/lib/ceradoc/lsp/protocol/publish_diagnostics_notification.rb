# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # The `textDocument/publishDiagnostics` notification (#710): the
      # uri and its diagnostics, which is the lint channel's
      # FileDiagnostics model verbatim — the server publishes the same
      # translated document `ceradoc lint --format lsp` emits, never a
      # second translation. A lutaml model: the JSON mapping is generated
      # from this declaration; no hand-rolled to_h, ever.
      class PublishDiagnosticsNotification < Lutaml::Model::Serializable
        METHOD = 'textDocument/publishDiagnostics'

        attribute :jsonrpc, :string
        attribute :method, :string
        attribute :params, Ceradoc::Lint::Channel::Lsp::FileDiagnostics

        json do
          map :jsonrpc, to: :jsonrpc
          map :method, to: :method
          map :params, to: :params
        end
      end
    end
  end
end
