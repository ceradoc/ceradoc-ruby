# frozen_string_literal: true

require 'json'
require 'digest'
require 'openssl'

module Ceradoc
  module Http
    # The request handler (#765): authenticates, routes, validates the
    # JSON request body against the endpoint's request model, dispatches
    # to the {Operations} handler and renders the response — or the JSON
    # error envelope {error: {code, message}} with the proper status.
    #
    # The same object serves the socket loop ({Server}) and an in-process
    # caller: {#call} takes a {Request} and returns a {Response}.
    #
    # @example An in-process conversion
    #   request = Ceradoc::Http::Request.new(
    #     http_method: 'POST', path: '/convert',
    #     body: '{"input":"= Title\\n","from":"asciidoc","to":"markdown"}'
    #   )
    #   Ceradoc::Http::Handler.new.call(request).status # => 200
    class Handler
      # @param token [String, nil] require this bearer token when set
      # @param operations [Operations, nil] the endpoint implementations;
      #   built with the token's security requirement when omitted
      def initialize(token: nil, operations: nil)
        @token = token
        @operations = operations || Operations.new(token_required: !token.nil?)
      end

      # Serve one request.
      #
      # @param request [Request]
      # @return [Response]
      def call(request)
        authenticate!(request)
        endpoint = route!(request)
        payload = request_for(endpoint, request)
        render(@operations.public_send(endpoint.handler, payload), endpoint)
      rescue ProtocolError => e
        Response.error(e)
      rescue Ceradoc::Error => e
        Response.error(ConversionRefused.new(e.message))
      rescue ArgumentError => e
        Response.error(BadRequest.new(e.message))
      rescue LoadError => e
        Response.error(InternalError.new(e.message))
      rescue StandardError => e
        Response.error(InternalError.new("#{e.class}: #{e.message}"))
      end

      private

      # Bearer-token auth with a constant-time compare over fixed-length
      # digests: the presented and the expected token are hashed to a
      # SHA-256 digest and compared with
      # OpenSSL.fixed_length_secure_compare, so neither the token length
      # nor a matching prefix leaks through timing.
      def authenticate!(request)
        return if @token.nil?

        presented = bearer_token(request)
        raise Unauthorized if presented.nil?

        expected = Digest::SHA256.digest(@token)
        actual = Digest::SHA256.digest(presented)
        raise Unauthorized unless OpenSSL.fixed_length_secure_compare(expected, actual)
      end

      # The token of the Authorization: Bearer header, or nil.
      def bearer_token(request)
        header = request.header('authorization')
        return nil if header.nil?

        scheme, token = header.split(' ', 2)
        return nil unless scheme&.casecmp?('bearer') && token

        token = token.strip
        token.empty? ? nil : token
      end

      # The endpoint for the request, or the proper routing error.
      def route!(request)
        endpoint = Endpoints.find(request.http_method, request.path)
        return endpoint if endpoint

        allowed = Endpoints.allowed_methods(request.path)
        raise NotFound, "no endpoint at #{request.path}" if allowed.empty?

        raise MethodNotAllowed.new(
          "#{request.http_method} is not allowed on #{request.path} (allowed: #{allowed.join(', ')})",
          allowed: allowed
        )
      end

      # The validated request model, or nil for a bodyless endpoint.
      def request_for(endpoint, request)
        return nil unless endpoint.request_body?

        body = parse_json(request.body)
        Schema.validate!(body, endpoint.request)
        endpoint.request.from_json(JSON.generate(body))
      end

      # The decoded JSON request body; malformed JSON is a 400.
      def parse_json(body)
        raise BadRequest, 'request body is required' if body.nil? || body.empty?

        JSON.parse(body)
      rescue JSON::ParserError => e
        raise BadRequest, "invalid JSON body: #{e.message}"
      end

      # Render the handler result: a response model's generated JSON, or
      # a JSON document a library model generated (a String).
      def render(result, endpoint)
        body = case result
               when String then result
               when Lutaml::Model::Serializable then result.to_json
               else raise InternalError, "unexpected handler result: #{result.class}"
               end
        Response.json(body, status: endpoint.success_status)
      end
    end
  end
end
