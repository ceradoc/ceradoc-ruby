# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Prompts
      # The `lint-and-fix` prompt (#766): lint a document, fix the
      # reported diagnostics and normalise its formatting.
      class LintAndFix < Prompt
        class << self
          def description
            'Lint a document, fix the reported diagnostics and normalise its formatting.'
          end

          def arguments
            {
              'document' => { 'type' => 'string', 'description' => 'The document text to lint and fix' }
            }
          end
        end

        private

        def run(arguments)
          message(<<~TEXT)
            Lint the following document and fix the problems it reports.

            Call the `lint` tool with the document's text and its `format`. For each diagnostic, correct the source without changing the document's meaning, then lint again until no diagnostics remain. If the format has a canonical formatter, call the `fmt` tool to normalise the document and lint the formatted result once more. Report the diagnostics found, the fixes applied and any that remain.

            --- BEGIN DOCUMENT ---
            #{arguments['document']}
            --- END DOCUMENT ---
          TEXT
        end
      end
    end
  end
end
