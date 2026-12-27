# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Tools
      # The `lint` tool: the model-driven rule run behind `ceradoc lint`,
      # emitted through the same JSON channel `--format json` uses.
      class Lint < Tool
        class << self
          def description
            'Lint document text with the model-driven rules and return the diagnostics as JSON.'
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
          diagnostics = TempSource.with(arguments['text'], format) do |path|
            Ceradoc::Lint.run(path, format: format)
          end

          Ceradoc::Lint::Channel.for('json').new.emit(diagnostics)
        end
      end
    end
  end
end
