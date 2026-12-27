# frozen_string_literal: true

module Ceradoc
  module Lsp
    # A protocol-level failure that answers with a JSON-RPC error object
    # carrying +code+ and +message+.
    class ProtocolError < Ceradoc::Error
      attr_reader :code

      def initialize(code, message)
        @code = code
        super(message)
      end
    end

    # -32602: a message's params do not have the shape the method
    # requires (JSON-RPC "Invalid params").
    class InvalidParams < ProtocolError
      def initialize(message)
        super(Ceradoc::Lsp::INVALID_PARAMS, message)
      end
    end
  end
end
