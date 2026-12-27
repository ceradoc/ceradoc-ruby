# frozen_string_literal: true

module Ceradoc
  module Mcp
    # A protocol problem the server answers with a JSON-RPC error
    # envelope: an unknown method, a request that is not JSON-RPC 2.0, or
    # `tools/call` arguments that do not match the tool's schema. A tool
    # failing on the document is not a protocol error — that is an
    # `isError` result (see Server#call_tool).
    class ProtocolError < StandardError
      attr_reader :code

      # @param code [Integer] a JSON-RPC 2.0 error code
      # @param message [String] human-readable explanation
      def initialize(code, message)
        @code = code
        super(message)
      end
    end

    # `tools/call` arguments that do not match the tool's declared schema
    # (JSON-RPC -32602 Invalid params): a missing required argument, an
    # argument of the wrong JSON type, or a non-object `arguments`.
    class InvalidParams < ProtocolError
      # @param message [String] what is wrong with the arguments
      def initialize(message)
        super(INVALID_PARAMS, message)
      end
    end
  end
end
