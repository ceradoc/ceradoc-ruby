# frozen_string_literal: true

module Ceradoc
  module Roundtrip
    module Fuzz
      # Seeded small mutations of a round-trip corpus input (#715).
      #
      # Every operator is a pure function of the text and the generator it is
      # handed, so the same seed replays the same mutation. An operator that
      # cannot apply to a text returns nil and the next operator of the
      # rotation is tried; an applied mutation always changes the text.
      #
      # @example
      #   mutation = Mutator.new(Random.new(1)).apply("= T\n\ntext\n")
      #   mutation.operator  # => one of OPERATORS
      #   mutation.text     # => the mutated text
      class Mutator
        # The result of one applied mutation.
        Result = Struct.new(:operator, :text) do
          def to_s = "#{operator}: #{text.inspect}"
        end

        PLAIN_LINES = ['inserted text', 'Another paragraph', 'alpha beta gamma'].freeze
        PUNCTUATION = ['*', '_', '`', '|', '=', '-', '+', ':'].freeze
        BLOCK_ATTRIBUTES = ['[source,ruby]', '[NOTE]', '[cols="1,1"]', '[quote]', '[example]'].freeze
        LIST_MARKERS = ['* ', '- ', '. ', '1. '].freeze
        TABLE_ROWS = ['| a | b |', '| a | b | c |', '|cell |cell'].freeze
        UNICODE_PUNCTUATION = {
          '—' => '--', '–' => '-', '“' => '"', '”' => '"',
          '…' => '...', '。' => '.', '、' => ','
        }.freeze
        INSERTED_UNICODE = ['—', '“', '”', '…'].freeze
        # A line that opens or closes a delimited block, or a table border.
        DELIMITER = %r[\A(?:\|={3,}|`{3,}|-{4,}|={4,}|~{4,}|\*{4,}|_{4,}|\+{4,}|/{4,}|\.{4,})\s*\z]

        # The operator names, in registration order.
        OPERATORS = %i[
          insert_line delete_line duplicate_line reorder_lines markup_punctuation
          indentation block_attribute list_marker table_row unicode_punctuation
          truncate_block
        ].freeze

        # Each operator is one method below; this table is the registration a
        # new operator adds itself to (no dispatch written by hand).
        def self.handlers
          @handlers ||= OPERATORS.to_h { |name| [name, instance_method(name)] }.freeze
        end

        def initialize(rng)
          @rng = rng
        end

        # Apply the first operator of a seeded rotation that changes +text+.
        #
        # @param text [String]
        # @return [Result]
        def apply(text)
          start = @rng.rand(OPERATORS.size)
          OPERATORS.size.times do |offset|
            operator = OPERATORS[(start + offset) % OPERATORS.size]
            mutated = apply_operator(operator, text)
            return Result.new(operator, mutated) unless mutated.nil? || mutated == text
          end
          # insert_line, markup_punctuation, block_attribute and table_row
          # change even an empty text, so a full rotation always applies.
          raise "no mutation operator applies to #{text.inspect}"
        end

        # Apply one named operator directly: nil when it cannot apply to the
        # text. Specs pin each operator's documented effect through this.
        #
        # @param operator [Symbol] one of {OPERATORS}
        # @param text [String]
        # @return [String, nil]
        def apply_operator(operator, text)
          Mutator.handlers.fetch(operator).bind_call(self, text)
        end

        private

        # Inserts a plain text line at a random line position.
        def insert_line(text)
          lines = text.lines
          lines.insert(@rng.rand(lines.size + 1), "#{PLAIN_LINES[@rng.rand(PLAIN_LINES.size)]}\n")
          lines.join
        end

        # Deletes a random line.
        def delete_line(text)
          lines = text.lines
          return nil if lines.empty?

          lines.delete_at(@rng.rand(lines.size))
          lines.join
        end

        # Duplicates a random line next to itself.
        def duplicate_line(text)
          lines = text.lines
          return nil if lines.empty?

          index = @rng.rand(lines.size)
          lines.insert(index, lines[index])
          lines.join
        end

        # Swaps a random adjacent pair of differing lines.
        def reorder_lines(text)
          lines = text.lines
          candidates = (0...(lines.size - 1)).reject { |i| lines[i] == lines[i + 1] }
          return nil if candidates.empty?

          index = candidates[@rng.rand(candidates.size)]
          lines[index], lines[index + 1] = lines[index + 1], lines[index]
          lines.join
        end

        # Inserts a 1-3 character run of markup punctuation at a random offset.
        def markup_punctuation(text)
          run = PUNCTUATION[@rng.rand(PUNCTUATION.size)] * (1 + @rng.rand(3))
          text.dup.insert(@rng.rand(text.length + 1), run)
        end

        # Strips the leading whitespace of an indented line, or indents a line
        # that has none by two spaces.
        def indentation(text)
          lines = text.lines
          candidates = lines.each_index.reject { |i| lines[i].strip.empty? }
          return nil if candidates.empty?

          index = candidates[@rng.rand(candidates.size)]
          lines[index] = lines[index].match?(/\A[ \t]/) ? lines[index].lstrip : "  #{lines[index]}"
          lines.join
        end

        # Inserts a block attribute line at a random line position.
        def block_attribute(text)
          lines = text.lines
          attribute = BLOCK_ATTRIBUTES[@rng.rand(BLOCK_ATTRIBUTES.size)]
          lines.insert(@rng.rand(lines.size + 1), "#{attribute}\n")
          lines.join
        end

        # Prefixes a non-blank line with a list marker.
        def list_marker(text)
          lines = text.lines
          candidates = lines.each_index.reject { |i| lines[i].strip.empty? }
          return nil if candidates.empty?

          index = candidates[@rng.rand(candidates.size)]
          lines[index] = "#{LIST_MARKERS[@rng.rand(LIST_MARKERS.size)]}#{lines[index]}"
          lines.join
        end

        # Inserts a `|`-delimited table row line at a random line position.
        def table_row(text)
          lines = text.lines
          lines.insert(@rng.rand(lines.size + 1), "#{TABLE_ROWS[@rng.rand(TABLE_ROWS.size)]}\n")
          lines.join
        end

        # Replaces one occurrence of a unicode punctuation character with its
        # ASCII spelling, or inserts one when the text has none.
        def unicode_punctuation(text)
          present = UNICODE_PUNCTUATION.keys.select { |char| text.include?(char) }
          unless present.empty?
            char = present[@rng.rand(present.size)]
            offsets = []
            offset = 0
            text.each_char do |character|
              offsets << offset if character == char
              offset += character.length
            end
            at = offsets[@rng.rand(offsets.size)]
            return "#{text[0, at]}#{UNICODE_PUNCTUATION.fetch(char)}#{text[(at + char.length)..]}"
          end

          text.dup.insert(@rng.rand(text.length + 1), INSERTED_UNICODE[@rng.rand(INSERTED_UNICODE.size)])
        end

        # Truncates the text at a random block delimiter line: that line and
        # everything after it is deleted, leaving an unclosed block.
        def truncate_block(text)
          lines = text.lines
          candidates = lines.each_index.select { |i| lines[i].chomp.match?(DELIMITER) }
          return nil if candidates.empty?

          lines[0...candidates[@rng.rand(candidates.size)]].join
        end
      end
    end
  end
end
