# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Tools
      # The `info` tool: the document statistics behind `ceradoc info`,
      # with the size and line count read off the text itself instead of a
      # file on disk.
      class Info < Tool
        class << self
          def description
            'Report document information (format, size, line count, title, element counts) as JSON.'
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
          text = arguments['text']
          format = format_argument(arguments)
          stats = Ceradoc.document_stats(Ceradoc.parse(text, format: format))

          info = { 'format' => format.to_s, 'size' => text.bytesize,
                   'lines' => text.lines.count }
          info['title'] = stats[:title] if stats[:title]
          info['child_count'] = stats[:child_count] if stats.key?(:child_count)
          info['element_counts'] = stats[:element_counts] if stats[:element_counts]&.any?

          JSON.pretty_generate(info)
        end
      end
    end
  end
end
