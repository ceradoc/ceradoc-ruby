# frozen_string_literal: true

require 'thor'

module Ceradoc
  module Http
    # The `ceradoc serve` command (#765) as a registered Thor::Group, so
    # the CLI class declares it in one line — its Metrics/ClassLength
    # budget is full, the same reason `ceradoc lsp` and `ceradoc watch`
    # are groups.
    #
    # The group's single task binds the TCPServer (127.0.0.1:9292 by
    # default; `--token` adds bearer-token auth), prints the address and
    # serves until interrupted; Ctrl-C exits 0.
    class Command < Thor::Group
      desc <<~DESC
        Serve the HTTP conversion API: an HTTP/1.1 JSON service over Ruby's
        stdlib TCPServer (no extra gem). Endpoints: GET /formats, GET /version,
        GET /openapi.json, and POST /convert, /parse, /lint, /fmt, /validate,
        /query, /diff and /fidelity — each calling the same Ceradoc library
        operation as the matching CLI command. Errors are JSON
        {error: {code, message}} with the proper status (400 invalid request,
        401 missing or wrong token, 422 conversion refused).

        Binds 127.0.0.1 by default. --token TOKEN requires
        `Authorization: Bearer TOKEN` on every request, compared in constant
        time. Request bodies are limited to 10 MiB. Ctrl-C exits 0.
      DESC

      class_option :host, desc: 'Bind address (default: 127.0.0.1)', type: :string,
                          default: Ceradoc::Http::DEFAULT_HOST
      class_option :port, desc: 'TCP port to listen on (default: 9292)', type: :numeric,
                          default: Ceradoc::Http::DEFAULT_PORT
      class_option :token, desc: 'Require this bearer token on every request',
                           type: :string

      def self.banner = 'ceradoc serve [OPTIONS]'

      def serve
        server = build_server
        server.bind
        $stdout.sync = true
        puts "Ceradoc HTTP API listening on http://#{server.host}:#{server.port}"
        server.run
        warn 'Ceradoc serve stopped.'
      rescue Interrupt
        server&.stop
        warn 'Ceradoc serve stopped.'
      rescue SocketError, SystemCallError, ArgumentError => e
        error "Error: #{e.message}"
        exit 1
      end

      private

      def build_server
        Server.new(host: option_or(:host, Http::DEFAULT_HOST),
                   port: option_or(:port, Http::DEFAULT_PORT),
                   token: token_option)
      end

      # An option's value, or +default+ when it was never set (a direct
      # instance call skips Thor's option defaults).
      def option_or(key, default)
        value = options[key]
        value.nil? ? default : value
      end

      # An empty --token is no token at all.
      def token_option
        token = options[:token]
        token.nil? || token.empty? ? nil : token
      end

      def error(message) = warn(message)
    end
  end
end
