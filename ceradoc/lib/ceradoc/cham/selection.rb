# frozen_string_literal: true

module Ceradoc
  module Cham
    # Raised when a `@range:` selection cannot be resolved against a
    # document. Carries a validation diagnostic code and a stable reason.
    class SelectionError < Error
      attr_reader :code, :reason

      def initialize(code, reason, message)
        @code = code
        @reason = reason
        super(message)
      end
    end

    # Resolver for the CHAM selection reference algebra (`@range:…`).
    # Pure: reads the parsed document and never mutates it. Offsets are
    # zero-based UTF-16 code units, matching marker offsets (CHAM §07).
    module Selection
      Position = Struct.new(:block, :offset)
      ResolvedRef = Struct.new(:space, :start_pos, :end_pos)

      module_function

      # Resolve a range target against `document`. Returns a hash with
      # `:space` (`:text`, `:title` or `:notes`) and, for text selections,
      # `:segments` (ordered per-block half-open UTF-16 ranges).
      # Raises SelectionError (CHAM013–CHAM016) on resolution failure.
      def resolve(document, target)
        fail_selection('CHAM013', 'invalid-ref', 'target is not a range selection') unless target&.type == 'range'
        fail_selection('CHAM013', 'invalid-ref', 'range selection is missing its start reference') unless target.start_operand&.ref

        start_ref = resolve_operand(document, target.start_operand)
        return selection_to_resolved(document, start_ref) unless target.end_operand

        end_ref = resolve_operand(document, target.end_operand)
        if start_ref.space != :text || end_ref.space != :text
          fail_selection(
            'CHAM016', 'mixed-space',
            'Range endpoints must both be in the text space ' \
            "(got #{start_ref.space} and #{end_ref.space})"
          )
        end

        from = start_ref.start_pos
        to = end_ref.end_pos
        order = compare_positions(from, to)
        fail_selection('CHAM015', 'invalid-range', 'Range start is after range end') if order.positive?
        fail_selection('CHAM015', 'empty-selection', 'Range selection is empty') if order.zero?

        normalize_text_selection(document, from, to)
      end

      def resolve_operand(document, operand)
        fail_selection('CHAM013', 'invalid-ref', 'selection operand is missing its reference') unless operand&.ref

        resolved = resolve_ref(document, operand.ref)
        return resolved if operand.edge.to_s.empty?

        unless resolved.space == :text
          fail_selection(
            'CHAM016', 'mixed-space',
            "#{operand.edge} edge is only valid on text-space references (got #{resolved.space})"
          )
        end
        point = operand.edge == 'start' ? resolved.start_pos : resolved.end_pos
        ResolvedRef.new(:text, point, point)
      end

      def resolve_ref(document, ref)
        blocks = Array(document.text_blocks)
        case ref.kind
        when 'block'
          text = block_text(blocks, ref.block)
          text_span(ref.block, 0, utf16_length(text))
        when 'char'
          text = block_text(blocks, ref.block)
          offset = checked_offset(text, ref.block, ref.offset)
          point = Position.new(ref.block, offset)
          ResolvedRef.new(:text, point, point)
        when 'line'
          line_span(blocks, ref)
        when 'marker'
          marker_span(document, blocks, ref)
        when 'section'
          section_span(document, blocks, ref)
        when 'quote'
          quote_span(blocks, ref)
        when 'piece'
          piece_span(blocks)
        when 'title'
          ResolvedRef.new(:title, nil, nil)
        when 'note'
          note_space(document, ref)
        when 'extension'
          name = "x-#{ref.extension_name}"
          name += ":#{ref.args}" unless ref.args.to_s.empty?
          fail_selection('CHAM013', 'unsupported-ref', "Unsupported extension reference #{name}")
        when nil, ''
          fail_selection('CHAM013', 'invalid-ref', 'selection reference is missing its kind')
        else
          fail_selection('CHAM013', 'invalid-ref', "Unknown selection reference kind #{ref.kind.inspect}")
        end
      end

      def selection_to_resolved(document, selection)
        case selection.space
        when :title
          { space: :title }
        when :notes
          { space: :notes }
        else
          order = compare_positions(selection.start_pos, selection.end_pos)
          fail_selection('CHAM015', 'invalid-range', 'Range start is after range end') if order.positive?
          fail_selection('CHAM015', 'empty-selection', 'Range selection is empty') if order.zero?
          normalize_text_selection(document, selection.start_pos, selection.end_pos)
        end
      end

      def normalize_text_selection(document, from, to)
        blocks = Array(document.text_blocks)
        segments = []
        if from.block == to.block
          segments << { block: from.block, start: from.offset, end: to.offset }
        else
          first_text = block_text(blocks, from.block)
          segments << { block: from.block, start: from.offset, end: utf16_length(first_text) } if from.offset < utf16_length(first_text)
          ((from.block + 1)...to.block).each do |block|
            text = block_text(blocks, block)
            segments << { block: block, start: 0, end: utf16_length(text) } unless text.empty?
          end
          if to.offset.positive?
            block_text(blocks, to.block)
            segments << { block: to.block, start: 0, end: to.offset }
          end
        end
        fail_selection('CHAM015', 'empty-selection', 'Range selection is empty') if segments.empty?
        { space: :text, segments: segments }
      end

      def text_span(block, start_offset, end_offset)
        start_pos = Position.new(block, start_offset)
        end_pos = Position.new(block, end_offset)
        ResolvedRef.new(:text, start_pos, end_pos)
      end

      def line_span(blocks, ref)
        block = ref.block
        text_block = block_record(blocks, block)
        display = text_block.display.nil? ? text_block.text.to_s : text_block.display.to_s
        lines = display.split("\n", -1)
        line = ref.line
        unless line.is_a?(Integer) && line >= 0 && line < lines.length
          fail_selection(
            'CHAM014', 'out-of-range',
            "Line #{line} out of range in block #{block} (#{lines.length} lines)"
          )
        end
        offset = 0
        lines[0...line].each { |previous| offset += utf16_length(previous) }
        text_span(block, offset, offset + utf16_length(lines[line]))
      end

      def marker_span(document, blocks, ref)
        marker = Array(document.markers).find { |candidate| candidate.id == ref.marker_id }
        fail_selection('CHAM014', 'missing-marker', "Marker {#{ref.marker_id}} not found in primary text") unless marker
        fail_selection('CHAM015', 'empty-selection', "Marker {#{ref.marker_id}} is empty and cannot be a range reference") if marker.length.to_i <= 0

        block = marker.block_index.to_i
        text = block_text(blocks, block)
        start_offset = marker.offset.to_i
        end_offset = start_offset + marker.length.to_i
        fail_selection('CHAM014', 'out-of-range', "Marker {#{ref.marker_id}} offset out of range in block #{block}") if start_offset.negative? || end_offset > utf16_length(text)
        text_span(block, start_offset, end_offset)
      end

      def section_span(document, blocks, ref)
        section = Array(document.text_sections).find { |candidate| candidate.index == ref.section }
        fail_selection('CHAM014', 'missing-section', "Section target references missing text section #{ref.section}") unless section
        start_block = section.start_block.to_i
        end_block = section.end_block.to_i
        fail_selection('CHAM015', 'empty-selection', "Text section #{ref.section} is empty") if end_block <= start_block
        first = start_block
        last = end_block - 1
        block_text(blocks, first)
        last_text = block_text(blocks, last)
        start_pos = Position.new(first, 0)
        end_pos = Position.new(last, utf16_length(last_text))
        ResolvedRef.new(:text, start_pos, end_pos)
      end

      def quote_span(blocks, ref)
        quote = ref.quote.to_s
        fail_selection('CHAM013', 'invalid-ref', 'quote reference is empty') if quote.empty?
        candidates = []
        blocks.each_with_index do |block, index|
          next unless ref.block.nil? || ref.block == index

          block_text = block.text.to_s
          from = 0
          loop do
            found = block_text.index(quote, from)
            break unless found

            start_offset = utf16_length(block_text[0...found])
            end_offset = utf16_length(block_text[0...(found + quote.length)])
            candidates << [index, start_offset, end_offset]
            from = found + 1
          end
        end
        if candidates.empty?
          hint = ref.block.nil? ? '' : " in block #{ref.block}"
          fail_selection('CHAM014', 'unresolved-text', "Text quote not found#{hint}: #{quote.inspect}")
        end
        fail_selection('CHAM014', 'ambiguous-text', "Text quote is ambiguous (#{candidates.length} matches): #{quote.inspect}") if candidates.length > 1

        block, start_offset, end_offset = candidates.first
        text_span(block, start_offset, end_offset)
      end

      def piece_span(blocks)
        fail_selection('CHAM015', 'empty-selection', 'Piece target requires at least one text block') if blocks.empty?
        last = blocks.length - 1
        start_pos = Position.new(0, 0)
        end_pos = Position.new(last, utf16_length(blocks[last].text.to_s))
        ResolvedRef.new(:text, start_pos, end_pos)
      end

      def note_space(document, ref)
        section_index = ref.section
        entry_index = ref.entry
        sections = Array(document.sections)
        section = (sections[section_index] if section_index.is_a?(Integer) && section_index >= 0)
        fail_selection('CHAM014', 'out-of-range', "Annotation section #{section_index} does not exist") unless section
        entries = Array(section.entries)
        fail_selection('CHAM014', 'out-of-range', "Annotation entry note:#{section_index}:#{entry_index} does not exist") unless entry_index.is_a?(Integer) && entry_index >= 0 && entry_index < entries.length
        ResolvedRef.new(:notes, nil, nil)
      end

      def block_record(blocks, block)
        unless block.is_a?(Integer) && block >= 0 && block < blocks.length
          fail_selection(
            'CHAM014', 'out-of-range',
            "Target references non-existent text block #{block} (max #{blocks.length - 1})"
          )
        end
        blocks[block]
      end

      def block_text(blocks, block)
        block_record(blocks, block).text.to_s
      end

      def checked_offset(text, block, offset)
        total = utf16_length(text)
        unless offset.is_a?(Integer) && offset >= 0 && offset <= total
          fail_selection(
            'CHAM014', 'out-of-range',
            "Character offset #{offset} out of range in block #{block} (length #{total})"
          )
        end
        unless utf16_boundary?(text, offset)
          fail_selection(
            'CHAM014', 'invalid-offset',
            "Character offset #{offset} in block #{block} falls inside a surrogate pair"
          )
        end
        offset
      end

      def compare_positions(left, right)
        return left.block <=> right.block if left.block != right.block

        left.offset <=> right.offset
      end

      def utf16_length(text)
        text.each_char.sum { |char| char.ord > 0xFFFF ? 2 : 1 }
      end

      def utf16_boundary?(text, offset)
        return true if offset.zero?

        cursor = 0
        text.each_char do |char|
          cursor += char.ord > 0xFFFF ? 2 : 1
          return true if cursor == offset
          return false if cursor > offset
        end
        false
      end

      def fail_selection(code, reason, message)
        raise SelectionError.new(code, reason, message)
      end
    end
  end
end
