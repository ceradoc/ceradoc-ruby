# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Tools
      # The `fidelity` tool: the fidelity report of a conversion — the
      # report behind `ceradoc convert --report` (Ceradoc::Fidelity.report),
      # emitted as the typed JSON document.
      #
      # A lossy conversion is a successful answer: the report (with its
      # losses, summary and `lossless: false`) comes back with `isError`
      # false. Only a conversion that cannot be performed at all — an
      # unknown format, a parse failure — is a tool error.
      class Fidelity < Tool
        class << self
          def description
            'Report what a conversion from one format to another loses, as JSON.'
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
          report = Ceradoc::Fidelity.report(arguments['text'],
                                            from: format_argument(arguments, 'from'),
                                            to: format_argument(arguments, 'to'))

          report.to_json(pretty: true)
        end
      end
    end
  end
end
