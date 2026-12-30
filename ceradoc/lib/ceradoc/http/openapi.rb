# frozen_string_literal: true

require 'json'

module Ceradoc
  module Http
    # The OpenAPI 3.1 description of the HTTP service (#765), served at
    # `GET /openapi.json`. Generated from the {Endpoints} catalogue and
    # the request/response models the server validates against — the same
    # definitions, never a hand-maintained copy.
    module OpenApi
      # The OpenAPI version the document declares.
      VERSION = '3.1.0'

      # The JSON Schema dialect OpenAPI 3.1 schemas are written in.
      JSON_SCHEMA_DIALECT = 'https://json-schema.org/draft/2020-12/schema'

      module_function

      # The OpenAPI 3.1 document as a JSON-ready Hash.
      #
      # @param security [Boolean] whether the bearer token is required on
      #   every operation (the server runs with --token)
      # @return [Hash]
      def document(security: false)
        doc = {
          'openapi' => VERSION,
          'jsonSchemaDialect' => JSON_SCHEMA_DIALECT,
          'info' => {
            'title' => 'Ceradoc HTTP API',
            'version' => Ceradoc::VERSION,
            'description' => 'The Ceradoc document conversion API: convert, parse, lint, ' \
                             'format, validate, query, diff and fidelity over HTTP/1.1 JSON.'
          },
          'paths' => paths,
          'components' => {
            'schemas' => { 'ErrorResponse' => Schema.json_schema(Protocol::ErrorResponse) },
            'securitySchemes' => {
              'bearerAuth' => {
                'type' => 'http',
                'scheme' => 'bearer',
                'description' => 'The token given to ceradoc serve --token.'
              }
            }
          }
        }
        doc['security'] = [{ 'bearerAuth' => [] }] if security
        doc
      end

      # The OpenAPI document as JSON.
      #
      # @param security [Boolean] whether the bearer token is required
      # @return [String]
      def to_json(security: false)
        JSON.generate(document(security: security))
      end

      # The paths object: one path item per endpoint path.
      def paths
        Endpoints.all.group_by(&:path).transform_values do |endpoints|
          endpoints.to_h { |endpoint| [endpoint.http_method.downcase, operation(endpoint)] }
        end
      end

      # One Operation object.
      def operation(endpoint)
        op = {
          'operationId' => endpoint.operation_id,
          'summary' => endpoint.summary
        }
        op['description'] = endpoint.description if endpoint.description
        op['requestBody'] = request_body(endpoint) if endpoint.request_body?
        op['responses'] = responses(endpoint)
        op
      end

      # The requestBody object of an endpoint that takes a JSON body.
      def request_body(endpoint)
        {
          'required' => true,
          'content' => {
            'application/json' => { 'schema' => Schema.json_schema(endpoint.request) }
          }
        }
      end

      # The responses object: the success response plus the error
      # envelopes every endpoint can answer.
      def responses(endpoint)
        responses = {
          endpoint.success_status.to_s => {
            'description' => success_description(endpoint),
            'content' => {
              'application/json' => { 'schema' => response_schema(endpoint) }
            }
          }
        }
        if endpoint.request_body?
          responses['400'] = error_response('Invalid request: malformed JSON or a body that ' \
                                            'does not match the schema')
          responses['422'] = error_response('The request was well formed but Ceradoc refused ' \
                                            'the operation')
        end
        responses['401'] = error_response('Missing or wrong bearer token (when the server ' \
                                          'runs with --token)')
        responses['500'] = error_response('Unexpected server error')
        responses
      end

      def success_description(endpoint)
        case endpoint.response
        when Hash then endpoint.response['description'] || 'Success'
        else "#{endpoint.summary}."
        end
      end

      def response_schema(endpoint)
        case endpoint.response
        when Hash then endpoint.response
        when Class then Schema.json_schema(endpoint.response)
        else { 'type' => 'object' }
        end
      end

      def error_response(description)
        {
          'description' => description,
          'content' => {
            'application/json' => {
              'schema' => { '$ref' => '#/components/schemas/ErrorResponse' }
            }
          }
        }
      end
    end
  end
end
