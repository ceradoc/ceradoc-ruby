# frozen_string_literal: true

module Ceradoc
  module Http
    # One HTTP endpoint of the service (#765): its route, the lutaml
    # request model that defines and validates its body, the response
    # model (or JSON Schema) its body has, and the {Operations} handler
    # that serves it.
    #
    # The catalogue ({Endpoints}) is the single source both the request
    # handler and the OpenAPI 3.1 generator read.
    class Endpoint
      # @return [String] uppercase HTTP method ("GET", "POST")
      attr_reader :http_method

      # @return [String] the request path (for example "/convert")
      attr_reader :path

      # @return [String] the OpenAPI operationId
      attr_reader :operation_id

      # @return [String] one-line summary
      attr_reader :summary

      # @return [String, nil] longer description
      attr_reader :description

      # @return [Class, nil] the Lutaml::Model::Serializable request body
      #   model; nil for a bodyless GET
      attr_reader :request

      # @return [Class, Hash, nil] the response body model, or the JSON
      #   Schema of a response document a library model generates
      attr_reader :response

      # @return [Symbol] the {Operations} method that serves the endpoint
      attr_reader :handler

      # @return [Integer] the HTTP status of a successful response
      attr_reader :success_status

      def initialize(http_method:, path:, operation_id:, summary:, handler:,
                     description: nil, request: nil, response: nil, success_status: 200)
        @http_method = http_method
        @path = path
        @operation_id = operation_id
        @summary = summary
        @description = description
        @request = request
        @response = response
        @handler = handler
        @success_status = success_status
      end

      # @return [Boolean] whether the endpoint takes a JSON request body
      def request_body?
        !request.nil?
      end
    end
  end
end
