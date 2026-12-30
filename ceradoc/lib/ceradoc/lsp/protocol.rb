# frozen_string_literal: true

module Ceradoc
  module Lsp
    # The LSP wire shapes the server speaks (#710), one lutaml model per
    # shape: attributes declared, JSON mappings generated — no
    # hand-rolled to_h, ever. Positions, ranges and diagnostics are the
    # lint channel's model family
    # ({Ceradoc::Lint::Channel::Lsp::Diagnostic} and friends); this
    # namespace adds only the shapes the server itself puts on the wire
    # (capabilities, edits, symbols, params and JSON-RPC envelopes).
    module Protocol
      autoload :ServerCapabilities, "#{__dir__}/protocol/server_capabilities"
      autoload :ServerInfo, "#{__dir__}/protocol/server_info"
      autoload :InitializeResult, "#{__dir__}/protocol/initialize_result"
      autoload :InitializeResponse, "#{__dir__}/protocol/initialize_response"
      autoload :NullResultResponse, "#{__dir__}/protocol/null_result_response"
      autoload :TextEdit, "#{__dir__}/protocol/text_edit"
      autoload :TextEditsResponse, "#{__dir__}/protocol/text_edits_response"
      autoload :DocumentSymbol, "#{__dir__}/protocol/document_symbol"
      autoload :DocumentSymbolsResponse, "#{__dir__}/protocol/document_symbols_response"
      autoload :ErrorObject, "#{__dir__}/protocol/error_object"
      autoload :ErrorResponse, "#{__dir__}/protocol/error_response"
      autoload :PublishDiagnosticsNotification,
               "#{__dir__}/protocol/publish_diagnostics_notification"
      autoload :TextDocumentIdentifier, "#{__dir__}/protocol/text_document_identifier"
      autoload :VersionedTextDocumentIdentifier,
               "#{__dir__}/protocol/versioned_text_document_identifier"
      autoload :TextDocumentContentChangeEvent,
               "#{__dir__}/protocol/text_document_content_change_event"
      autoload :DidOpenParams, "#{__dir__}/protocol/did_open_params"
      autoload :DidChangeParams, "#{__dir__}/protocol/did_change_params"
      autoload :TextDocumentParams, "#{__dir__}/protocol/text_document_params"
      autoload :TextDocumentPositionParams,
               "#{__dir__}/protocol/text_document_position_params"
      autoload :Location, "#{__dir__}/protocol/location"
      autoload :LocationResponse, "#{__dir__}/protocol/location_response"
      autoload :LocationsResponse, "#{__dir__}/protocol/locations_response"
      autoload :DocumentLink, "#{__dir__}/protocol/document_link"
      autoload :DocumentLinksResponse,
               "#{__dir__}/protocol/document_links_response"
      autoload :ReferenceContext, "#{__dir__}/protocol/reference_context"
      autoload :ReferencesParams, "#{__dir__}/protocol/references_params"
      autoload :PrepareRenameResult, "#{__dir__}/protocol/prepare_rename_result"
      autoload :PrepareRenameResponse,
               "#{__dir__}/protocol/prepare_rename_response"
      autoload :RenameParams, "#{__dir__}/protocol/rename_params"
      autoload :RenameOptions, "#{__dir__}/protocol/rename_options"
      autoload :RenameResponse, "#{__dir__}/protocol/rename_response"
      autoload :OptionalVersionedTextDocumentIdentifier,
               "#{__dir__}/protocol/optional_versioned_text_document_identifier"
      autoload :TextDocumentEdit, "#{__dir__}/protocol/text_document_edit"
      autoload :WorkspaceEdit, "#{__dir__}/protocol/workspace_edit"
      autoload :CodeActionContext, "#{__dir__}/protocol/code_action_context"
      autoload :CodeActionParams, "#{__dir__}/protocol/code_action_params"
      autoload :CodeAction, "#{__dir__}/protocol/code_action"
      autoload :CodeActionsResponse,
               "#{__dir__}/protocol/code_actions_response"
    end
  end
end
