# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Tools
      # The `query` tool: the selector engine behind `ceradoc query`,
      # answering the matches as the JSON array `--output json` prints.
      class Query < Tool
        class << self
          def description
            'Query document elements with a CSS-like selector and return the matches as a JSON array.'
          end

          def arguments
            {
              'text' => { 'type' => 'string', 'description' => 'Document text' },
              'format' => { 'type' => 'string', 'description' => 'Source format (asciidoc, markdown, ...)' },
              'selector' => { 'type' => 'string',
                              'description' => 'CSS-like selector (section, paragraph, #id, .class)' }
            }
          end
        end

        private

        def run(arguments)
          document = Ceradoc.parse(arguments['text'], format: format_argument(arguments))
          matches = Ceradoc::Query.query(document, arguments['selector'])

          # ResultSet#map returns a ResultSet; the CLI's JSON output is the
          # plain array of descriptions, so read it through to_a.
          JSON.pretty_generate(matches.to_a.map { |element| Ceradoc.describe_element(element) })
        end
      end
    end
  end
end
