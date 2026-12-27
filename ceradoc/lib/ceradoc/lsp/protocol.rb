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
    end
  end
end
