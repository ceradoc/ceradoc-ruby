# frozen_string_literal: true

require 'json'
require 'tmpdir'
require 'yaml'

module Ceradoc
  module Http
    # The endpoint implementations (#765): each handler calls the same
    # Ceradoc library call its CLI command makes and returns either a
    # response model (whose JSON lutaml generates) or the JSON document a
    # library model already generates (the CoreModel, the lint channel,
    # the diff and fidelity reports). There is no second implementation of
    # convert, parse, lint, fmt, validate, query, diff or fidelity here.
    class Operations
      # The serialization options `ceradoc convert` accepts, and the
      # subset the library takes as Symbols.
      CONVERT_OPTIONS = %i[
        toc toc_levels section_numbers section_number_levels
        lang theme asset_delivery allow_unresolved_includes
      ].freeze

      SYMBOL_OPTIONS = %i[theme asset_delivery].freeze

      # @param token_required [Boolean] whether the server requires a
      #   bearer token; reflected in the OpenAPI security requirement
      def initialize(token_required: false)
        @token_required = token_required
      end

      # GET /formats
      #
      # @param _request [nil]
      # @return [Protocol::FormatsResponse]
      def formats(_request)
        Protocol::FormatsResponse.new(formats: format_capabilities)
      end

      # GET /version
      #
      # @param _request [nil]
      # @return [Protocol::VersionResponse]
      def version(_request)
        Protocol::VersionResponse.new(
          version: Ceradoc::VERSION,
          formats: format_capabilities,
          native: Ceradoc::Native.available?
        )
      end

      # GET /openapi.json
      #
      # @param _request [nil]
      # @return [String] the OpenAPI 3.1 document as JSON
      def openapi(_request)
        OpenApi.to_json(security: @token_required)
      end

      # POST /convert
      #
      # @param request [Protocol::ConvertRequest]
      # @return [Protocol::ConvertResponse]
      def convert(request)
        output = Ceradoc.convert(
          request.input,
          from: resolve_format(request.from),
          to: resolve_format(request.to),
          **convert_options(request)
        )
        Protocol::ConvertResponse.new(output: output)
      end

      # POST /parse
      #
      # @param request [Protocol::ParseRequest]
      # @return [String] the generated JSON of the CoreModel or format model
      def parse(request)
        format = resolve_format(request.format)
        model = if request.model == 'format'
                  parse_format_model(request.input, format)
                else
                  Ceradoc.parse(request.input, format: format)
                end
        model.to_json
      end

      # POST /lint
      #
      # @param request [Protocol::LintRequest]
      # @return [String] the lint JSON channel document
      def lint(request)
        format = resolve_format(request.format)
        diagnostics = Ceradoc::Lint.run_text(
          request.input,
          format: format,
          anchor: anchor_for(format),
          only: request.only,
          except: request.except
        )
        Ceradoc::Lint::Channel.for('json')
                              .new(policy_layers: policy_layers(request))
                              .emit(diagnostics)
      end

      # POST /fmt
      #
      # @param request [Protocol::FmtRequest]
      # @return [Protocol::FmtResponse]
      def fmt(request)
        format = resolve_format(request.format)
        Protocol::FmtResponse.new(output: Ceradoc::Formatter.format(request.input, format: format))
      end

      # POST /validate
      #
      # @param request [Protocol::ValidateRequest]
      # @return [Protocol::ValidateResponse]
      def validate(request)
        format = resolve_format(request.format)
        result = with_temp_source(request.input, format) do |path|
          Ceradoc.validate_file(path, format: format)
        end

        Protocol::ValidateResponse.new(
          valid: result.valid?,
          error_count: result.error_count,
          warning_count: result.warning_count,
          errors: result.errors.map { |issue| validation_issue(issue) },
          warnings: result.warnings.map { |issue| validation_issue(issue) }
        )
      end

      # POST /query
      #
      # @param request [Protocol::QueryRequest]
      # @return [Protocol::QueryResponse]
      def query(request)
        document = Ceradoc.parse(request.input, format: resolve_format(request.format))
        matches = Ceradoc::Query.query(document, request.selector)
        Protocol::QueryResponse.new(
          matches: matches.to_a.map { |element| Ceradoc.describe_element(element) }
        )
      end

      # POST /diff
      #
      # @param request [Protocol::DiffRequest]
      # @return [String] the semantic diff report as generated JSON
      def diff(request)
        report = Ceradoc.diff(
          request.a,
          request.b,
          from_a: resolve_format(request.from_a),
          from_b: resolve_format(request.from_b)
        )
        report.to_json
      end

      # POST /fidelity
      #
      # @param request [Protocol::FidelityRequest]
      # @return [String] the fidelity report as generated JSON
      def fidelity(request)
        report = Ceradoc::Fidelity.report(
          request.input,
          from: resolve_format(request.from),
          to: resolve_format(request.to)
        )
        report.to_json
      end

      private

      # The format capability table as wire models, in registry order.
      def format_capabilities
        Ceradoc.format_capabilities.map do |name, capabilities|
          Protocol::FormatCapability.new(
            name: name.to_s,
            parse: capabilities[:parse],
            serialize: capabilities[:serialize]
          )
        end
      end

      # The format as the registry spells it, once it is known to be
      # registered — so a typo is a refused conversion, not an empty lint
      # run or a nil parse.
      def resolve_format(name)
        format = Ceradoc.normalize_format(name)
        return format if Ceradoc.context.get_format(format)

        raise Ceradoc::UnsupportedFormatError.new(format,
                                                  available: Ceradoc.context.registered_formats)
      end

      # The format's own model (the `parse` half of its module), for
      # `POST /parse` with model "format".
      def parse_format_model(input, format)
        format_module = Ceradoc.context.get_format(format)
        unless format_module
          raise Ceradoc::UnsupportedFormatError.new(format,
                                                    available: Ceradoc.context.registered_formats)
        end
        raise Ceradoc::Error, "format #{format} has no format model parser" unless
          format_module.public_methods.include?(:parse)

        format_module.parse(input)
      end

      # The `POST /convert` options the request set, in the shape the
      # library takes (nil options are omitted, so the library defaults
      # apply).
      def convert_options(request)
        CONVERT_OPTIONS.each_with_object({}) do |key, options|
          value = request.public_send(key)
          next if value.nil?

          options[key] = SYMBOL_OPTIONS.include?(key) ? value.to_sym : value
        end
      end

      # One validation issue as its wire model.
      def validation_issue(issue)
        Protocol::ValidationIssue.new(
          message: issue.message,
          path: issue.path,
          code: issue.code&.to_s
        )
      end

      # Policy layers from their YAML documents, in precedence order.
      def policy_layers(request)
        Array(request.policy_layers).map do |yaml|
          Ceradoc::Lint::PolicyLayer.from_yaml(yaml)
        rescue StandardError => e
          raise BadRequest, "invalid policy layer: #{e.message}"
        end
      end

      # The diagnostic anchor for a document that only exists as text:
      # the format's canonical extension so it reads as a file name.
      def anchor_for(format)
        "input#{extension_for(format)}"
      end

      def extension_for(format)
        options = Ceradoc.context.registry.options_for(format) || {}
        Array(options[:extensions]).first || ".#{format}"
      end

      # The transient source file the path-based library entry points
      # (Ceradoc.validate_file) need for text that arrived in a request
      # body — the same adapter the MCP server uses.
      def with_temp_source(text, format)
        Dir.mktmpdir('ceradoc-http') do |dir|
          path = File.join(dir, "document#{extension_for(format)}")
          File.write(path, text)
          yield path
        end
      end
    end
  end
end
