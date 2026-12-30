# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Prompts
      # The `review-diff` prompt (#766): review the semantic changes
      # between an old and a new version of a document, using the
      # `diff` tool and the `fidelity` tool.
      class ReviewDiff < Prompt
        class << self
          def description
            'Review the semantic changes between an old and a new version of a document.'
          end

          def arguments
            {
              'old' => { 'type' => 'string', 'description' => 'The old document text' },
              'new' => { 'type' => 'string', 'description' => 'The new document text' }
            }
          end
        end

        private

        def run(arguments)
          message(<<~TEXT)
            Review the changes between the old and new versions of the document below.

            Call the `diff` tool with the old document as `a` and the new document as `b`, passing `from_a` and `from_b` when their formats are not obvious. Read the summary and the report's changes (added, removed, changed, moved), then explain what changed meaningfully and flag anything a reviewer should check. If the formats differ, call the `fidelity` tool to report what a conversion between them would lose.

            --- BEGIN OLD DOCUMENT ---
            #{arguments['old']}
            --- END OLD DOCUMENT ---

            --- BEGIN NEW DOCUMENT ---
            #{arguments['new']}
            --- END NEW DOCUMENT ---
          TEXT
        end
      end
    end
  end
end
