# frozen_string_literal: true

module Ceradoc
  module Http
    # The HTTP wire shapes the service speaks (#765), one lutaml model per
    # shape: attributes declared with their type, requirement and
    # description, JSON mappings generated — no hand-rolled to_h, ever.
    #
    # The endpoint catalogue ({Ceradoc::Http::Endpoints}) names each
    # request model, and both the request validator ({Ceradoc::Http::Schema})
    # and the OpenAPI 3.1 generator ({Ceradoc::Http::OpenApi}) read the
    # same attribute declarations, so the validation the server performs
    # and the schema it publishes cannot drift apart.
    module Protocol
      autoload :ErrorObject, "#{__dir__}/protocol/error_object"
      autoload :ErrorResponse, "#{__dir__}/protocol/error_response"
      autoload :FormatCapability, "#{__dir__}/protocol/format_capability"
      autoload :FormatsResponse, "#{__dir__}/protocol/formats_response"
      autoload :VersionResponse, "#{__dir__}/protocol/version_response"
      autoload :ConvertRequest, "#{__dir__}/protocol/convert_request"
      autoload :ConvertResponse, "#{__dir__}/protocol/convert_response"
      autoload :ParseRequest, "#{__dir__}/protocol/parse_request"
      autoload :LintRequest, "#{__dir__}/protocol/lint_request"
      autoload :FmtRequest, "#{__dir__}/protocol/fmt_request"
      autoload :FmtResponse, "#{__dir__}/protocol/fmt_response"
      autoload :ValidateRequest, "#{__dir__}/protocol/validate_request"
      autoload :ValidationIssue, "#{__dir__}/protocol/validation_issue"
      autoload :ValidateResponse, "#{__dir__}/protocol/validate_response"
      autoload :QueryRequest, "#{__dir__}/protocol/query_request"
      autoload :QueryResponse, "#{__dir__}/protocol/query_response"
      autoload :DiffRequest, "#{__dir__}/protocol/diff_request"
      autoload :FidelityRequest, "#{__dir__}/protocol/fidelity_request"
    end
  end
end
