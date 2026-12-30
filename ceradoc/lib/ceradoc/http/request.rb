# frozen_string_literal: true

module Ceradoc
  module Http
    # One HTTP/1.1 request (#765): the method, path, query, headers and
    # body, plus the reader that parses a raw request off a socket.
    #
    # The reader is deliberately small and strict, matching the service's
    # shape: a loopback TCP server with a fixed request size limit and a
    # close-after-response connection policy. Chunked transfer encoding
    # is refused rather than half-supported.
    class Request
      # @return [String] uppercase HTTP method ("GET", "POST")
      attr_reader :http_method

      # @return [String] request path, without the query string
      attr_reader :path

      # @return [String, nil] raw query string, when present
      attr_reader :query

      # @return [Hash] headers, lowercase name => value
      attr_reader :headers

      # @return [String] request body
      attr_reader :body

      def initialize(http_method:, path:, query: nil, headers: {}, body: '')
        @http_method = http_method.to_s.upcase
        @path = path
        @query = query
        @headers = headers.transform_keys { |key| key.to_s.downcase }
        @body = body.to_s
      end

      # The value of one header, case-insensitively.
      #
      # @param name [String]
      # @return [String, nil]
      def header(name)
        headers[name.to_s.downcase]
      end

      class << self
        # Read one HTTP/1.1 request from +socket+.
        #
        # @param socket [IO] the client socket
        # @param max_bytes [Integer] largest accepted body, in bytes
        # @param max_header_bytes [Integer] largest accepted header block
        # @return [Request]
        # @raise [BadRequest] on a malformed request line, header or body
        # @raise [PayloadTooLarge] when Content-Length exceeds +max_bytes+
        def read(socket, max_bytes: MAX_REQUEST_BYTES, max_header_bytes: MAX_HEADER_BYTES)
          line = read_line(socket)
          raise BadRequest, 'empty request' if line.nil?

          verb, target, version = line.split
          raise BadRequest, "malformed request line: #{line.inspect}" unless verb && target && version&.start_with?('HTTP/1.')

          path, query = target.split('?', 2)
          headers = read_headers(socket, max_header_bytes)
          body = read_body(socket, headers, max_bytes)
          new(http_method: verb, path: path, query: query, headers: headers, body: body)
        end

        private

        # One CRLF-terminated line without the terminator, nil at EOF.
        def read_line(socket)
          line = socket.gets("\r\n")
          return nil if line.nil?

          line.chomp("\r\n")
        end

        # The header block as lowercase name => value.
        def read_headers(socket, max_bytes)
          headers = {}
          total = 0
          loop do
            line = read_line(socket)
            raise BadRequest, 'incomplete request headers' if line.nil?
            break if line.empty?

            total += line.bytesize + 2
            raise BadRequest, 'request headers too large' if total > max_bytes

            name, value = line.split(':', 2)
            raise BadRequest, "malformed header: #{line.inspect}" if name.nil? || value.nil? || name.empty? || name.match?(/\s/)

            store_header(headers, name.downcase, value.strip)
          end
          headers
        end

        def store_header(headers, key, value)
          raise BadRequest, 'duplicate Content-Length header' if key == 'content-length' && headers.key?(key)

          headers[key] = headers.key?(key) ? "#{headers[key]}, #{value}" : value
        end

        # The body of Content-Length bytes; an oversized body is a 413.
        def read_body(socket, headers, max_bytes)
          raise BadRequest, 'chunked transfer encoding is not supported' if headers.key?('transfer-encoding')

          content_length = headers['content-length']
          return '' if content_length.nil?
          raise BadRequest, 'invalid Content-Length header' unless content_length.match?(/\A\d+\z/)

          length = content_length.to_i
          raise PayloadTooLarge, max_bytes if length > max_bytes
          return '' if length.zero?

          body = socket.read(length)
          raise BadRequest, 'incomplete request body' if body.nil? || body.bytesize != length

          body
        end
      end
    end
  end
end
