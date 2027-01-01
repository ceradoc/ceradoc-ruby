# frozen_string_literal: true

require 'json'

module Ceradoc
  module ExternalReferences
    module Validators
      # Built-in JSON syntax validator: parses the document and reports a
      # structured diagnostic on failure.
      class Json
        def call(reference)
          content = ExternalReferences.realize(reference)
          JSON.parse(content)
          []
        rescue JSON::ParserError => e
          [
            Diagnostic.new(
              code: 'invalid_json',
              severity: Diagnostic::SEVERITY_ERROR,
              message: e.message,
              source: reference.resolved_path || reference.source,
              line: reference.line,
              column: reference.column,
              target: reference.target,
              element_id: reference.element_id,
              element_path: reference.element_path,
              validator: 'json'
            )
          ]
        end
      end
    end
  end
end
