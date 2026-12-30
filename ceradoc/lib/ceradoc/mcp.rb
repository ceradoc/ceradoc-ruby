# frozen_string_literal: true

require 'json'

module Ceradoc
  # Model Context Protocol server (#709).
  #
  # `ceradoc mcp` speaks MCP on stdio, so any MCP client (Claude Code, a
  # desktop client, an IDE agent) can call Ceradoc's document operations
  # as tools with nothing to install beyond the gem.
  #
  # The transport is newline-delimited JSON-RPC 2.0 over two IO objects
  # ({Server} takes `input:`/`output:` and defaults to `$stdin`/`$stdout`).
  # Every tool is a thin adapter ({Tools}) over the same library call its
  # CLI command makes — there is no second implementation of convert,
  # parse, lint, fmt, validate, query, info, formats, diff, fidelity or
  # version, and the server itself only owns the protocol: the handshake,
  # the catalogues and the error envelopes. {Resources} exposes data a
  # client can read without a tool call (the format catalogue, the
  # reference docs pages, a local document's CoreModel), and {Prompts}
  # exposes reusable workflows (`convert-document`, `review-diff`,
  # `lint-and-fix`) (#766).
  #
  # @example Serving the protocol on the standard streams
  #   Ceradoc::Mcp::Server.new.run
  #
  # @example Driving a server in-process
  #   output = StringIO.new
  #   Ceradoc::Mcp::Server.new(input: StringIO.new(request), output: output).run
  module Mcp
    # The MCP specification revision this server speaks.
    PROTOCOL_VERSION = '2025-06-18'

    # The name reported to the client in the `initialize` serverInfo.
    SERVER_NAME = 'ceradoc'

    # ---- JSON-RPC 2.0 error codes the server answers with ----
    PARSE_ERROR = -32_700
    INVALID_REQUEST = -32_600
    METHOD_NOT_FOUND = -32_601
    INVALID_PARAMS = -32_602
    INTERNAL_ERROR = -32_603

    # The MCP error code for an unknown resource (`resources/read`).
    RESOURCE_NOT_FOUND = -32_002

    autoload :Server, "#{__dir__}/mcp/server"
    autoload :Tool, "#{__dir__}/mcp/tool"
    autoload :Tools, "#{__dir__}/mcp/tools"
    autoload :Resource, "#{__dir__}/mcp/resource"
    autoload :Resources, "#{__dir__}/mcp/resources"
    autoload :Prompt, "#{__dir__}/mcp/prompt"
    autoload :Prompts, "#{__dir__}/mcp/prompts"
    autoload :TempSource, "#{__dir__}/mcp/temp_source"
    autoload :ProtocolError, "#{__dir__}/mcp/errors"
    autoload :InvalidParams, "#{__dir__}/mcp/errors"
    autoload :ResourceNotFound, "#{__dir__}/mcp/errors"
  end
end
