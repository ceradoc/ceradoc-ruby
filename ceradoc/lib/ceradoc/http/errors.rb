# frozen_string_literal: true

module Ceradoc
  module Http
    # A protocol-level failure the HTTP service answers with a JSON error
    # envelope, {error: {code, message}}, and the HTTP status that goes
    # with it. Raised by the request parser, the handler and the socket
    # loop; {Response.error} turns one into a full response.
    class ProtocolError < StandardError
      # @return [Integer] the HTTP status code
      attr_reader :status

      # @return [String] the machine-readable error code
      attr_reader :code

      # @return [Hash] extra response headers (Allow, WWW-Authenticate, ...)
      attr_reader :headers

      def initialize(message, status:, code:, headers: {})
        @status = status
        @code = code
        @headers = headers
        super(message)
      end
    end

    # 400: the request is malformed or its body does not match the
    # endpoint's declared request model.
    class BadRequest < ProtocolError
      def initialize(message)
        super(message, status: 400, code: 'invalid_request')
      end
    end

    # 401: the server runs with a token and the bearer token is missing
    # or wrong.
    class Unauthorized < ProtocolError
      def initialize(message = 'missing or invalid bearer token')
        super(message, status: 401, code: 'unauthorized',
                       headers: { 'WWW-Authenticate' => 'Bearer' })
      end
    end

    # 404: no endpoint lives at this path.
    class NotFound < ProtocolError
      def initialize(message)
        super(message, status: 404, code: 'not_found')
      end
    end

    # 405: the path exists, but not for this HTTP method.
    class MethodNotAllowed < ProtocolError
      def initialize(message, allowed:)
        super(message, status: 405, code: 'method_not_allowed',
                       headers: { 'Allow' => allowed.join(', ') })
      end
    end

    # 413: the request body exceeds the server's size limit.
    class PayloadTooLarge < ProtocolError
      def initialize(limit = Ceradoc::Http::MAX_REQUEST_BYTES)
        super("request body exceeds the #{limit}-byte limit",
              status: 413, code: 'payload_too_large')
      end
    end

    # 422: the request was well formed but Ceradoc refused the operation —
    # an unregistered format, a parse error, a format with no formatter,
    # an invalid selector, and so on.
    class ConversionRefused < ProtocolError
      def initialize(message)
        super(message, status: 422, code: 'conversion_refused')
      end
    end

    # 500: an unexpected server fault.
    class InternalError < ProtocolError
      def initialize(message)
        super(message, status: 500, code: 'internal_error')
      end
    end
  end
end
