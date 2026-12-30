# frozen_string_literal: true

module Ceradoc
  module Mcp
    # The prompt catalogue of the MCP server (#766): one {Prompt}
    # subclass per reusable Ceradoc workflow, in wire order.
    #
    # A new prompt is a new class file, one autoload entry and one
    # registry entry — the server never changes (OCP).
    module Prompts
      autoload :ConvertDocument, "#{__dir__}/prompts/convert_document"
      autoload :ReviewDiff, "#{__dir__}/prompts/review_diff"
      autoload :LintAndFix, "#{__dir__}/prompts/lint_and_fix"

      # Prompt name on the wire -> prompt class, in the order `prompts/list`
      # reports them.
      REGISTRY = {
        'convert-document' => ConvertDocument,
        'review-diff' => ReviewDiff,
        'lint-and-fix' => LintAndFix
      }.freeze

      class << self
        # Every prompt's `prompts/list` definition, in catalogue order.
        #
        # @return [Array<Hash>]
        def definitions
          REGISTRY.values.map(&:definition)
        end

        # The prompt class registered under +name+.
        #
        # @param name [String] the wire name
        # @return [Class, nil] the Prompt subclass, nil for an unknown name
        def find(name)
          REGISTRY[name.to_s]
        end
      end
    end
  end
end
