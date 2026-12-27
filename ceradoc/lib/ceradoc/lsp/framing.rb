# frozen_string_literal: true

module Ceradoc
  module Lsp
    # The LSP base-protocol framing (#710): every message is a header
    # block carrying `Content-Length: N`, a blank line, and N bytes of
    # JSON-RPC body — on the input and on the output alike.
    #
    # A frame that carries no usable +Content-Length+ header is skipped:
    # the reader keeps scanning for the next header block, so garbage on
    # the stream cannot end the server.
    class Framing
      # One header line: `Name: value` (names are case-insensitive).
      HEADER = /\A([A-Za-z0-9-]+):[ \t]*(.*?)[ \t]*\z/
      CONTENT_LENGTH = 'content-length'

      # @param input [IO] byte stream of incoming frames, $stdin by default
      # @param output [IO] byte stream of outgoing frames, $stdout by default
      def initialize(input: $stdin, output: $stdout)
        @input = input
        @output = output
      end

      # Yield the JSON body of every complete frame, in order, until the
      # input is exhausted. A header block without a parseable
      # +Content-Length+ is skipped; a truncated body ends the stream.
      def each_frame
        while (headers = read_headers)
          length = content_length(headers)
          next unless length

          body = @input.read(length)
          next unless body && body.bytesize == length

          yield body
        end
      end

      # Write one JSON body as a frame.
      #
      # @param body [String] the JSON text
      def write(body)
        @output.write("Content-Length: #{body.bytesize}\r\n\r\n#{body}")
        @output.flush
      end

      private

      # One header block, its lines collected up to the blank line that
      # ends it; nil at end of input.
      def read_headers
        lines = []
        while (line = @input.gets)
          return lines if ["\r\n", "\n"].include?(line)

          lines << line
        end
        lines.empty? ? nil : lines
      end

      # The frame length the headers declare, or nil when they declare
      # none this server can read.
      def content_length(headers)
        headers.each do |line|
          match = HEADER.match(line.chomp)
          next unless match && match[1].downcase == CONTENT_LENGTH

          length = Integer(match[2], exception: false)
          return length if length&.positive?
        end
        nil
      end
    end
  end
end
