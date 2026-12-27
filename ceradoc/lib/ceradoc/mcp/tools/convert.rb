# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Tools
      # The `convert` tool: document text in one format -> the same
      # document in another, through {Ceradoc.convert} — the call behind
      # `ceradoc convert`.
      class Convert < Tool
        class << self
          def description
            'Convert a document from one format to another and return the converted text.'
          end

          def arguments
            {
              'text' => { 'type' => 'string', 'description' => 'Source document text' },
              'from' => { 'type' => 'string',
                          'description' => 'Source format (asciidoc, markdown, html, docx, ...)' },
              'to' => { 'type' => 'string',
                        'description' => 'Target format (markdown, asciidoc, html, ...)' }
            }
          end
        end

        private

        def run(arguments)
          Ceradoc.convert(arguments['text'],
                          from: format_argument(arguments, 'from'),
                          to: format_argument(arguments, 'to'))
        end
      end
    end
  end
end
