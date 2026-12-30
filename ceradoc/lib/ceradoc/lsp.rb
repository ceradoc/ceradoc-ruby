# frozen_string_literal: true

module Ceradoc
  # Language Server Protocol server (#710): `ceradoc lsp`.
  #
  # Editors talk to language tooling over LSP — JSON-RPC 2.0 on stdio,
  # each message framed with a `Content-Length` header ({Framing}). This
  # server serves every Ceradoc syntax: it keeps an in-memory document
  # store ({DocumentStore}) and answers the protocol methods from the
  # same library calls the CLI makes — live lint diagnostics through the
  # model-driven rule sets and the existing lint LSP channel,
  # canonical-formatting edits from {Ceradoc::Formatter}, and the
  # section outline from the CoreModel ({Symbols}). The server owns only
  # the protocol: no second implementation of lint, formatting or
  # parsing lives here.
  #
  # @example Serving the protocol on the standard streams
  #   Ceradoc::Lsp::Server.new.run
  #
  # @example Driving a server in-process
  #   output = StringIO.new
  #   Ceradoc::Lsp::Server.new(input: StringIO.new(frames), output: output).run
  module Lsp
    # The JSON-RPC version every message carries.
    JSONRPC_VERSION = '2.0'

    # The name reported to the client in the `initialize` serverInfo.
    SERVER_NAME = 'ceradoc'

    # The LSP revision the advertised capabilities follow.
    PROTOCOL_VERSION = '3.17'

    # ---- JSON-RPC 2.0 error codes the server answers with ----
    PARSE_ERROR = -32_700
    INVALID_REQUEST = -32_600
    METHOD_NOT_FOUND = -32_601
    INVALID_PARAMS = -32_602
    INTERNAL_ERROR = -32_603

    autoload :Framing, "#{__dir__}/lsp/framing"
    autoload :Text, "#{__dir__}/lsp/text"
    autoload :Languages, "#{__dir__}/lsp/languages"
    autoload :Document, "#{__dir__}/lsp/document"
    autoload :DocumentStore, "#{__dir__}/lsp/document_store"
    autoload :Symbols, "#{__dir__}/lsp/symbols"
    autoload :Workspace, "#{__dir__}/lsp/workspace"
    autoload :Protocol, "#{__dir__}/lsp/protocol"
    autoload :Server, "#{__dir__}/lsp/server"
    autoload :Command, "#{__dir__}/lsp/command"
    autoload :ProtocolError, "#{__dir__}/lsp/errors"
    autoload :InvalidParams, "#{__dir__}/lsp/errors"
  end
end
