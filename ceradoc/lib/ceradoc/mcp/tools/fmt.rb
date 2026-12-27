# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Tools
      # The `fmt` tool: canonical formatting through the same framework
      # `ceradoc fmt` runs.
      class Fmt < Tool
        class << self
          def description
            'Canonical-format document text and return the canonical text.'
          end

          def arguments
            {
              'text' => { 'type' => 'string', 'description' => 'Document text' },
              'format' => { 'type' => 'string',
                            'description' => 'Source format (asciidoc, markdown, latex, rst, selagraph)' }
            }
          end
        end

        private

        def run(arguments)
          Ceradoc::Formatter.format(arguments['text'], format: format_argument(arguments))
        end
      end
    end
  end
end
