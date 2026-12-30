# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Prompts
      # The `convert-document` prompt (#766): convert a document to a
      # target format and report what the conversion loses.
      class ConvertDocument < Prompt
        class << self
          def description
            'Convert a document to a target format and report what the conversion loses.'
          end

          def arguments
            {
              'input' => { 'type' => 'string', 'description' => 'The document text to convert' },
              'to' => { 'type' => 'string',
                        'description' => 'Target format (markdown, asciidoc, html, ...)' }
            }
          end
        end

        private

        def run(arguments)
          target = arguments['to']
          message(<<~TEXT)
            Convert the following document to #{target} format.

            Use the `convert` tool: pass the document text as `text`, its source format as `from`, and #{target.inspect} as `to`. Then call the `fidelity` tool with the same `text`, `from` and `to` to report anything the conversion loses. Return the converted document and summarise the losses for the user.

            --- BEGIN DOCUMENT ---
            #{arguments['input']}
            --- END DOCUMENT ---
          TEXT
        end
      end
    end
  end
end
