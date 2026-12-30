# frozen_string_literal: true

require 'socket'

module Ceradoc
  module Http
    # The TCP server behind `ceradoc serve` (#765): a stdlib TCPServer
    # bound to 127.0.0.1:9292 by default, accepting HTTP/1.1 connections
    # and answering each through the {Handler}.
    #
    # Each connection is read on its own thread so an idle client cannot
    # stall the accept loop, while the handler itself runs under a mutex:
    # library operations (the native parse lane included) are serialized
    # rather than run concurrently.
    #
    # {#bind} is separate from {#run} so a caller — the CLI command, a
    # spec — can read the bound address (including the port the kernel
    # picked for `--port 0`) before the accept loop starts.
    class Server
      # @return [String] bind address
      attr_reader :host

      # @return [Integer] bound port (the kernel's choice after {#bind}
      #   when port 0 was requested)
      attr_reader :port

      # @return [Integer] largest accepted request body, in bytes
      attr_reader :max_request_bytes

      # @param host [String] bind address, loopback by default
      # @param port [Integer] TCP port (0 lets the kernel choose)
      # @param token [String, nil] require this bearer token when set
      # @param handler [Handler, nil] overrides the default handler
      # @param max_request_bytes [Integer] request body limit
      def initialize(host: DEFAULT_HOST, port: DEFAULT_PORT, token: nil,
                     handler: nil, max_request_bytes: MAX_REQUEST_BYTES)
        @host = host
        @port = port
        @handler = handler || Handler.new(token: token)
        @max_request_bytes = max_request_bytes
        @socket = nil
        @clients = []
        @mutex = Mutex.new
      end

      # Bind the listening socket and resolve the actual port.
      #
      # @return [self]
      def bind
        @socket = TCPServer.new(host, port)
        @port = @socket.addr[1]
        self
      end

      # Serve connections until {#stop} (or an interrupt) closes the
      # listening socket.
      def run
        bind unless @socket
        while (client = accept)
          @clients << Thread.new(client) { |socket| serve_connection(socket) }
        end
      ensure
        stop
        @clients.each { |thread| thread.join(1) }
      end

      # Stop accepting connections and close the listening socket.
      def stop
        socket = @socket
        @socket = nil
        socket&.close unless socket&.closed?
      end

      private

      # One accepted client, or nil once the listening socket closes.
      def accept
        socket = @socket
        return nil if socket.nil?

        socket.accept
      rescue IOError, SystemCallError
        nil
      end

      # Read one request from +client+, answer it and close the socket.
      def serve_connection(client)
        client.timeout = READ_TIMEOUT
        request = Request.read(client, max_bytes: max_request_bytes)
        write(client, @mutex.synchronize { @handler.call(request) })
      rescue ProtocolError => e
        write(client, Response.error(e))
      rescue IOError, SystemCallError
        # client disconnected, timed out or reset: nothing to answer
      ensure
        client.close unless client.closed?
      end

      def write(client, response)
        client.write(response.to_http)
      end
    end
  end
end
