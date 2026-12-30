# frozen_string_literal: true

module Ceradoc
  # HTTP conversion API (#765): `ceradoc serve`.
  #
  # A small dependency-free HTTP/1.1 JSON service over Ruby's stdlib
  # TCPServer (no new gem). It exposes the same library operations as the
  # CLI and the MCP server: convert, parse, lint, fmt, validate, query,
  # diff and fidelity, plus the capability tables (`/formats`, `/version`)
  # and an OpenAPI 3.1 description of the service at `/openapi.json`.
  #
  # The server owns only the protocol: request parsing ({Request}), the
  # route and option definitions ({Endpoints}, {Protocol}), request
  # validation ({Schema}), the JSON error envelopes ({ProtocolError}),
  # the OpenAPI generator ({OpenApi}) and the socket loop ({Server}).
  # Every endpoint calls the same Ceradoc library call its CLI command
  # makes ({Operations}).
  #
  # @example Serving on the default loopback address
  #   Ceradoc::Http::Server.new.run
  #
  # @example Driving one request in-process
  #   request = Ceradoc::Http::Request.new(http_method: 'GET', path: '/formats')
  #   response = Ceradoc::Http::Handler.new.call(request)
  #   response.status # => 200
  module Http
    # Default bind address: loopback only, never exposed by accident.
    DEFAULT_HOST = '127.0.0.1'

    # Default TCP port.
    DEFAULT_PORT = 9292

    # Largest accepted request body, in bytes.
    MAX_REQUEST_BYTES = 10 * 1024 * 1024

    # Largest accepted request header block, in bytes.
    MAX_HEADER_BYTES = 64 * 1024

    # Seconds an idle client connection may hold before it is dropped.
    READ_TIMEOUT = 30

    # Content type every response carries.
    CONTENT_TYPE = 'application/json'

    autoload :Protocol, "#{__dir__}/http/protocol"
    autoload :ProtocolError, "#{__dir__}/http/errors"
    autoload :BadRequest, "#{__dir__}/http/errors"
    autoload :Unauthorized, "#{__dir__}/http/errors"
    autoload :NotFound, "#{__dir__}/http/errors"
    autoload :MethodNotAllowed, "#{__dir__}/http/errors"
    autoload :PayloadTooLarge, "#{__dir__}/http/errors"
    autoload :ConversionRefused, "#{__dir__}/http/errors"
    autoload :InternalError, "#{__dir__}/http/errors"
    autoload :Request, "#{__dir__}/http/request"
    autoload :Response, "#{__dir__}/http/response"
    autoload :Schema, "#{__dir__}/http/schema"
    autoload :Endpoint, "#{__dir__}/http/endpoint"
    autoload :Endpoints, "#{__dir__}/http/endpoints"
    autoload :Operations, "#{__dir__}/http/operations"
    autoload :Handler, "#{__dir__}/http/handler"
    autoload :Server, "#{__dir__}/http/server"
    autoload :OpenApi, "#{__dir__}/http/openapi"
    autoload :Command, "#{__dir__}/http/command"
  end
end
