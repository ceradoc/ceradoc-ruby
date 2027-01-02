# frozen_string_literal: true

module Ceradoc
  module Cham
    # Shared syntax for the CHAM selection reference algebra (`@range:…`).
    # The parser, serializer and CoreModel transform all route range target
    # handling through this module so the grammar has one implementation.
    module TargetSyntax
      KEYWORDS = %w[marker section block quote char line note].freeze
      QUOTE_REF = /\A(\d+)(?=:\[)/
      EXTENSION_REF = /\Ax-([A-Za-z0-9_]+)((?::[A-Za-z0-9_]+)*)/
      PREFIX = '@range:'

      module_function

      # Parse a full `@range:…` target line. Returns `[target, consumed]`
      # where `consumed` is the number of characters consumed from `line`,
      # or nil when malformed.
      def parse_range(line, offset: PREFIX.length)
        return nil unless line.length > offset
        return nil if JsText.whitespace?(line[offset])

        parsed = parse_operand(line, offset)
        return nil unless parsed

        operand, cursor = parsed
        end_operand = nil
        if line[cursor] == '-'
          parsed_end = parse_operand(line, cursor + 1)
          return nil unless parsed_end

          end_operand, cursor = parsed_end
        end
        return nil unless end_boundary?(line, cursor)

        target = Model::AnnotationTarget.new(
          type: 'range', start_operand: operand, end_operand: end_operand
        )
        [target, cursor]
      end

      # Parse a standalone `@range:…` target string (no trailing entry text).
      def parse_range_raw(raw)
        text = raw.to_s
        return nil unless text.start_with?(PREFIX)

        parsed = parse_range(text)
        return nil unless parsed && parsed[1] == text.length

        parsed[0]
      end

      def serialize_range(target)
        start_operand = serialize_operand(target.start_operand)
        return nil unless start_operand

        ending = nil
        if target.end_operand
          ending = serialize_operand(target.end_operand)
          return nil unless ending
        end
        "#{PREFIX}#{start_operand}#{ending ? "-#{ending}" : ''}"
      end

      def serialize_operand(operand)
        return nil unless operand&.ref

        ref = serialize_ref(operand.ref)
        return nil unless ref

        operand.edge.to_s.empty? ? ref : "#{ref}.#{operand.edge}"
      end

      def serialize_ref(ref)
        case ref.kind
        when 'block' then "block:#{ref.block}"
        when 'char' then "char:#{ref.block}:#{ref.offset}"
        when 'line' then "line:#{ref.block}:#{ref.line}"
        when 'marker' then "marker:#{ref.marker_id}"
        when 'section' then "section:#{ref.section}"
        when 'quote'
          prefix = ref.block.nil? ? '' : "#{ref.block}:"
          "quote:#{prefix}[#{ref.quote}]"
        when 'piece' then 'piece'
        when 'title' then 'title'
        when 'note' then "note:#{ref.section}:#{ref.entry}"
        when 'extension'
          args = ref.args.to_s.split(':').reject(&:empty?)
          suffix = args.map { |arg| ":#{arg}" }.join
          "x-#{ref.extension_name}#{suffix}"
        end
      end

      def parse_operand(line, pos)
        parsed = parse_ref(line, pos)
        return nil unless parsed

        ref, cursor = parsed
        edge = parse_edge(line, cursor)
        cursor += edge ? edge.length + 1 : 0
        return nil if edge && !boundary?(line, cursor)

        operand = Model::SelectionOperand.new(ref: ref, edge: edge)
        [operand, cursor]
      end

      def parse_edge(line, pos)
        %w[start end].find do |edge|
          line[pos, edge.length + 1] == ".#{edge}" &&
            boundary?(line, pos + edge.length + 1)
        end
      end

      def parse_ref(line, pos)
        extension = parse_extension_ref(line, pos)
        return extension if extension

        %w[piece title].each do |keyword|
          next unless line[pos, keyword.length] == keyword

          cursor = pos + keyword.length
          next unless keyword_boundary?(line, cursor)

          return [Model::SelectionRef.new(kind: keyword), cursor]
        end

        KEYWORDS.each do |keyword|
          prefix = "#{keyword}:"
          next unless line[pos, prefix.length] == prefix

          cursor = pos + prefix.length
          return parse_quote_ref(line, cursor) if keyword == 'quote'

          first = read_uint(line, cursor)
          return nil unless first

          value, cursor = first
          case keyword
          when 'block'
            return [Model::SelectionRef.new(kind: 'block', block: value), cursor]
          when 'marker'
            return [Model::SelectionRef.new(kind: 'marker', marker_id: value), cursor]
          when 'section'
            return [Model::SelectionRef.new(kind: 'section', section: value), cursor]
          end
          return nil unless line[cursor] == ':'

          second = read_uint(line, cursor + 1)
          return nil unless second

          second_value, cursor = second
          ref = case keyword
                when 'char'
                  Model::SelectionRef.new(kind: 'char', block: value, offset: second_value)
                when 'line'
                  Model::SelectionRef.new(kind: 'line', block: value, line: second_value)
                when 'note'
                  Model::SelectionRef.new(kind: 'note', section: value, entry: second_value)
                end
          return [ref, cursor] if ref
        end
        nil
      end

      def parse_extension_ref(line, pos)
        match = EXTENSION_REF.match(line[pos..].to_s)
        return nil unless match

        cursor = pos + match[0].length
        return nil unless boundary?(line, cursor)

        args = match[2].empty? ? nil : match[2].delete_prefix(':')
        ref = Model::SelectionRef.new(
          kind: 'extension', extension_name: match[1], args: args
        )
        [ref, cursor]
      end

      def parse_quote_ref(line, cursor)
        block = nil
        unless line[cursor] == '['
          match = QUOTE_REF.match(line[cursor..].to_s)
          return nil unless match

          block = match[1].to_i
          cursor += match[0].length + 1
        end
        return nil unless line[cursor] == '['

        close = line.index(']', cursor + 1)
        return nil unless close

        quote = line[(cursor + 1)...close]
        return nil if quote.empty? || quote.include?("\n")

        ref = Model::SelectionRef.new(
          kind: 'quote', quote: quote,
          block: block
        )
        [ref, close + 1]
      end

      def read_uint(line, pos)
        match = /\A\d+/.match(line[pos..].to_s)
        return nil unless match

        [match[0].to_i, pos + match[0].length]
      end

      def keyword_boundary?(line, pos)
        ch = line[pos]
        ch.nil? || ch == '-' || ch == '.' || JsText.whitespace?(ch)
      end

      def boundary?(line, pos)
        ch = line[pos]
        ch.nil? || ch == '-' || ch == '.' || JsText.whitespace?(ch)
      end

      def end_boundary?(line, pos)
        ch = line[pos]
        ch.nil? || JsText.whitespace?(ch)
      end
    end
  end
end
