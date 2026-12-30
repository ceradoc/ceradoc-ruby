# frozen_string_literal: true

module Ceradoc
  module Http
    # The endpoint catalogue of the HTTP conversion API (#765): the
    # routes, the request/response models and the {Operations} handlers,
    # in wire order.
    #
    # This table is the single source of truth for the service: the
    # {Handler} routes and validates against it, and {OpenApi} generates
    # /openapi.json from it. Adding an endpoint is one {Endpoint} entry
    # and one {Operations} method.
    module Endpoints
      # The response schema of a document a library model generates
      # itself (the CoreModel JSON, the lint JSON channel, the diff and
      # fidelity reports): an object, described rather than re-declared.
      def self.document_schema(description)
        { 'type' => 'object', 'description' => description }
      end

      REGISTRY = [
        Endpoint.new(
          http_method: 'GET', path: '/formats', operation_id: 'formats',
          summary: 'List supported formats',
          description: 'Every registered format with its parse and serialize capabilities — ' \
                       'the ceradoc formats capability table as JSON.',
          handler: :formats, response: Protocol::FormatsResponse
        ),
        Endpoint.new(
          http_method: 'GET', path: '/version', operation_id: 'version',
          summary: 'Report the Ceradoc version',
          description: 'The Ceradoc version, the supported formats and whether the native ' \
                       'engine is available.',
          handler: :version, response: Protocol::VersionResponse
        ),
        Endpoint.new(
          http_method: 'GET', path: '/openapi.json', operation_id: 'openapi',
          summary: 'OpenAPI 3.1 description of this API',
          description: 'The OpenAPI 3.1 document describing every endpoint, generated from ' \
                       'the same request definitions the server validates with.',
          handler: :openapi,
          response: document_schema('An OpenAPI 3.1 document.')
        ),
        Endpoint.new(
          http_method: 'POST', path: '/convert', operation_id: 'convert',
          summary: 'Convert a document from one format to another',
          description: 'The ceradoc convert operation over text: parse the source format and ' \
                       'serialize it in the target format, with the same serialization options ' \
                       'the CLI accepts (table of contents, section numbering, language, ' \
                       'theme, asset delivery).',
          handler: :convert,
          request: Protocol::ConvertRequest,
          response: Protocol::ConvertResponse
        ),
        Endpoint.new(
          http_method: 'POST', path: '/parse', operation_id: 'parse',
          summary: 'Parse a document into its model',
          description: 'The ceradoc parse operation: the document text parsed to the canonical ' \
                       'CoreModel hub (model "core", the default) or to the format\'s own model ' \
                       '(model "format"), returned as the generated JSON of that model.',
          handler: :parse,
          request: Protocol::ParseRequest,
          response: document_schema(
            'The parsed document as generated JSON: the CoreModel hub (model "core") or the ' \
            'format model (model "format").'
          )
        ),
        Endpoint.new(
          http_method: 'POST', path: '/lint', operation_id: 'lint',
          summary: 'Lint a document with the model-driven rules',
          description: 'The ceradoc lint rule set over text, emitted through the lint JSON ' \
                       'channel. only and except select rule ids; policy_layers are YAML ' \
                       'policy documents, later documents win.',
          handler: :lint,
          request: Protocol::LintRequest,
          response: document_schema('The lint JSON channel document: {"diagnostics": [...]}.')
        ),
        Endpoint.new(
          http_method: 'POST', path: '/fmt', operation_id: 'fmt',
          summary: 'Canonical-format a document',
          description: 'The ceradoc fmt operation: the canonical text of the document in its ' \
                       'format.',
          handler: :fmt,
          request: Protocol::FmtRequest,
          response: Protocol::FmtResponse
        ),
        Endpoint.new(
          http_method: 'POST', path: '/validate', operation_id: 'validate',
          summary: 'Validate a document against its schema',
          description: 'The ceradoc validate operation: whether the document is valid, with ' \
                       'its errors and warnings.',
          handler: :validate,
          request: Protocol::ValidateRequest,
          response: Protocol::ValidateResponse
        ),
        Endpoint.new(
          http_method: 'POST', path: '/query', operation_id: 'query',
          summary: 'Query document elements with a CSS-like selector',
          description: 'The ceradoc query --output json operation: the matching elements as ' \
                       'one-line descriptions, in document order.',
          handler: :query,
          request: Protocol::QueryRequest,
          response: Protocol::QueryResponse
        ),
        Endpoint.new(
          http_method: 'POST', path: '/diff', operation_id: 'diff',
          summary: 'Compare two documents semantically',
          description: 'The ceradoc diff --format json operation: both documents parse to ' \
                       'the CoreModel (they may be in different formats) and every change is ' \
                       'reported at its structural path.',
          handler: :diff,
          request: Protocol::DiffRequest,
          response: document_schema(
            'The semantic diff report (Ceradoc::Diff::Report): {"changes": [...]}.'
          )
        ),
        Endpoint.new(
          http_method: 'POST', path: '/fidelity', operation_id: 'fidelity',
          summary: 'Report what a conversion loses',
          description: 'The ceradoc convert --report fidelity report as JSON: whether the ' \
                       'conversion from the source format to the target format is lossless, ' \
                       'and each loss with its path, element class, treatment and reason.',
          handler: :fidelity,
          request: Protocol::FidelityRequest,
          response: document_schema('The fidelity report (Ceradoc::Fidelity::Report).')
        )
      ].freeze

      class << self
        # Every endpoint, in catalogue order.
        #
        # @return [Array<Endpoint>]
        def all
          REGISTRY
        end

        # The endpoint serving +http_method+ at +path+, or nil.
        #
        # @param http_method [String] uppercase HTTP method
        # @param path [String] request path
        # @return [Endpoint, nil]
        def find(http_method, path)
          REGISTRY.find do |endpoint|
            endpoint.http_method == http_method && endpoint.path == path
          end
        end

        # The HTTP methods any endpoint serves at +path+ (for the 405
        # Allow header and the error message).
        #
        # @param path [String]
        # @return [Array<String>]
        def allowed_methods(path)
          REGISTRY.select { |endpoint| endpoint.path == path }.map(&:http_method)
        end
      end
    end
  end
end
