# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Tools
      # The `parse` tool: document text -> the canonical CoreModel, as the
      # JSON its generated lutaml mappings produce (the model behind every
      # CLI command).
      class Parse < Tool
        class << self
          def description
            'Parse document text into the canonical CoreModel and return it as JSON.'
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
          Ceradoc.parse(arguments['text'], format: format_argument(arguments)).to_json
        end
      end
    end
  end
end
