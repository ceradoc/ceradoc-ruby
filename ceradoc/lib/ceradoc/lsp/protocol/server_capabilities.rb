# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP ServerCapabilities as this server advertises them (#710,
      # navigation #764): full-document text sync (1), document
      # formatting, document symbols, go-to-definition, document links,
      # references, rename (with prepareRename) and code actions. A
      # lutaml model — the JSON mapping is generated from this
      # declaration; no hand-rolled to_h, ever.
      class ServerCapabilities < Lutaml::Model::Serializable
        # TextDocumentSyncKind.Full: every change carries the whole text.
        FULL_SYNC = 1

        attribute :text_document_sync, :integer
        attribute :document_formatting_provider, :boolean
        attribute :document_symbol_provider, :boolean
        attribute :definition_provider, :boolean
        attribute :document_link_provider, :boolean
        attribute :references_provider, :boolean
        attribute :rename_provider, RenameOptions
        attribute :code_action_provider, :boolean

        json do
          map :textDocumentSync, to: :text_document_sync
          map :documentFormattingProvider, to: :document_formatting_provider
          map :documentSymbolProvider, to: :document_symbol_provider
          map :definitionProvider, to: :definition_provider
          map :documentLinkProvider, to: :document_link_provider
          map :referencesProvider, to: :references_provider
          map :renameProvider, to: :rename_provider
          map :codeActionProvider, to: :code_action_provider
        end
      end
    end
  end
end
