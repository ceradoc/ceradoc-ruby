# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Tools
      # The `diff` tool: semantic document diff at the CoreModel level —
      # the call behind `ceradoc diff`. The two sides may be in different
      # formats, because both land on CoreModel.
      #
      # The default answer is two content blocks: a one-line human
      # summary and the typed report JSON (`Ceradoc::Diff::Report#to_json`,
      # the `ceradoc diff --format json` channel). `format: "text"`
      # returns the report's text-channel lines (`Ceradoc::Diff::Report#to_s`,
      # the `ceradoc diff --format text` channel) instead of the JSON.
      class Diff < Tool
        class << self
          def description
            'Compare two documents semantically and return the changes as a report.'
          end

          def arguments
            {
              'a' => { 'type' => 'string', 'description' => 'Old document text' },
              'b' => { 'type' => 'string', 'description' => 'New document text' },
              'from_a' => { 'type' => 'string',
                            'description' => 'Format of the old document (asciidoc, markdown, ...)' },
              'from_b' => { 'type' => 'string',
                            'description' => 'Format of the new document (asciidoc, markdown, ...)' },
              'format' => { 'type' => 'string',
                            'description' => 'Output format: json (default), text' }
            }
          end

          def optional_arguments
            %w[from_a from_b format]
          end
        end

        private

        def run(arguments)
          report = Ceradoc.diff(arguments['a'], arguments['b'],
                                from_a: optional_format(arguments, 'from_a'),
                                from_b: optional_format(arguments, 'from_b'))

          [summary(report), body(report, arguments['format'])].reject(&:empty?)
        end

        # A format argument when the caller supplied one, nil when omitted.
        def optional_format(arguments, key)
          format_argument(arguments, key) unless arguments[key].nil?
        end

        # The report on the requested output channel: the generated JSON
        # document (default), or the report's own text lines.
        def body(report, format)
          case (format || 'json').to_s
          when 'json' then report.to_json(pretty: true)
          when 'text' then report.to_s
          else
            raise ArgumentError, "unknown diff format #{format.inspect} (json, text)"
          end
        end

        # The human summary line: `N changes: a added, r removed, c changed,
        # m moved`.
        def summary(report)
          counts = report.changes.map(&:kind).tally
          noun = report.size == 1 ? 'change' : 'changes'

          "#{report.size} #{noun}: #{counts.fetch('added', 0)} added, " \
            "#{counts.fetch('removed', 0)} removed, #{counts.fetch('changed', 0)} changed, " \
            "#{counts.fetch('moved', 0)} moved"
        end
      end
    end
  end
end
