# frozen_string_literal: true

module Ceradoc
  module Http
    # One HTTP/1.1 response (#765): status, headers and a JSON body, and
    # the writer that turns it into the bytes on the wire. Every response
    # is JSON, and the connection closes after it (`Connection: close`).
    class Response
      # HTTP reason phrases for the statuses the service answers with.
      REASONS = {
        200 => 'OK',
        400 => 'Bad Request',
        401 => 'Unauthorized',
        404 => 'Not Found',
        405 => 'Method Not Allowed',
        413 => 'Payload Too Large',
        422 => 'Unprocessable Content',
        500 => 'Internal Server Error'
      }.freeze

      # @return [Integer] HTTP status code
      attr_reader :status

      # @return [Hash] extra response headers
      attr_reader :headers

      # @return [String] response body (JSON)
      attr_reader :body

      def initialize(status: 200, body: '', headers: {})
        @status = status
        @body = body.to_s
        @headers = headers
      end

      # A JSON response.
      #
      # @param body [String] the JSON body
      # @param status [Integer] HTTP status code
      # @param headers [Hash] extra headers
      # @return [Response]
      def self.json(body, status: 200, headers: {})
        new(status: status, body: body, headers: headers)
      end

      # The JSON error envelope response for a {ProtocolError}:
      # {error: {code, message}} with the error's status and headers.
      #
      # @param error [ProtocolError]
      # @return [Response]
      def self.error(error)
        payload = Ceradoc::Http::Protocol::ErrorResponse.new(
          error: Ceradoc::Http::Protocol::ErrorObject.new(
            code: error.code,
            message: error.message
          )
        )
        new(status: error.status, body: payload.to_json, headers: error.headers)
      end

      # The response as HTTP/1.1 wire bytes: status line, Content-Type,
      # Content-Length, Connection: close and any extra headers, then the
      # body.
      #
      # @return [String]
      def to_http
        wire_headers = {
          'Content-Type' => Ceradoc::Http::CONTENT_TYPE,
          'Content-Length' => body.bytesize.to_s,
          'Connection' => 'close'
        }.merge(headers)

        lines = wire_headers.map { |name, value| "#{name}: #{value}\r\n" }.join
        "HTTP/1.1 #{status} #{reason}\r\n#{lines}\r\n#{body}"
      end

      # The reason phrase of the status.
      def reason
        REASONS.fetch(status, 'Error')
      end
    end
  end
end
