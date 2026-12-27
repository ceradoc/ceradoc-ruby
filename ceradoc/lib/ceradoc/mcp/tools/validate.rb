# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Tools
      # The `validate` tool: the schema validation behind
      # `ceradoc validate` (Ceradoc.validate_file), reported as JSON.
      class Validate < Tool
        class << self
          def description
            'Validate document text against its schema and return the result as JSON.'
          end

          def arguments
            {
              'text' => { 'type' => 'string', 'description' => 'Document text' },
              'format' => { 'type' => 'string', 'description' => 'Source format (asciidoc, markdown, ...)' }
            }
          end
        end

        private

        def run(arguments)
          format = format_argument(arguments)
          result = TempSource.with(arguments['text'], format) do |path|
            Ceradoc.validate_file(path, format: format)
          end

          JSON.pretty_generate(result.to_h)
        end
      end
    end
  end
end
