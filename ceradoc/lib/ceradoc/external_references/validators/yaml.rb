# frozen_string_literal: true

require 'yaml'

module Ceradoc
  module ExternalReferences
    module Validators
      # Built-in YAML syntax validator: parses the document and reports a
      # structured diagnostic with the YAML error location on failure.
      class Yaml
        def call(reference)
          content = ExternalReferences.realize(reference)
          Psych.parse(content)
          []
        rescue Psych::SyntaxError => e
          [
            Diagnostic.new(
              code: 'invalid_yaml',
              severity: Diagnostic::SEVERITY_ERROR,
              message: e.message,
              source: reference.resolved_path || reference.source,
              line: e.line,
              column: e.column ? e.column + 1 : nil,
              target: reference.target,
              element_id: reference.element_id,
              element_path: reference.element_path,
              validator: 'yaml'
            )
          ]
        end
      end
    end
  end
end
