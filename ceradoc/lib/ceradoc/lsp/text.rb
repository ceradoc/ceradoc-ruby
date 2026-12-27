# frozen_string_literal: true

module Ceradoc
  module Lsp
    # Line and column arithmetic over a document's text in the LSP
    # vocabulary (#710): positions are zero-based, and character offsets
    # count UTF-16 code units — the protocol's default position encoding.
    # The position and range models are the lint channel's own
    # ({Ceradoc::Lint::Channel::Lsp::Position}, +PositionRange+): the
    # server adds no second spelling of the wire vocabulary.
    module Text
      module_function

      # @return [Integer] the number of lines; a trailing newline ends
      #   the last line without starting a new one
      def line_count(text)
        text.lines.count
      end

      # @return [Integer] the line's length in UTF-16 code units,
      #   excluding its line terminator
      def line_length(text, line)
        raw = text.lines[line]
        return 0 if raw.nil?

        raw.chomp.encode(Encoding::UTF_16LE).bytesize / 2
      end

      def start_position
        position(0, 0)
      end

      # The position one past the document's last line — the end of a
      # whole-document range. Clients clamp a line past the document.
      def end_position(text)
        position(line_count(text), 0)
      end

      # The range covering the whole document.
      def whole_range(text)
        range(start_position, end_position(text))
      end

      # The range of one line's content (the selection range of a
      # heading).
      def line_range(text, line)
        range(position(line, 0), position(line, line_length(text, line)))
      end

      def position(line, character)
        Ceradoc::Lint::Channel::Lsp::Position.new(line: line, character: character)
      end

      def range(start_position, end_position)
        Ceradoc::Lint::Channel::Lsp::PositionRange.new(
          start: start_position, end: end_position
        )
      end
    end
  end
end
