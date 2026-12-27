# frozen_string_literal: true

module Ceradoc
  module Lsp
    # The section outline of a CoreModel document as the LSP
    # DocumentSymbol hierarchy (#710).
    #
    # Every section becomes a symbol: its name is the section title, its
    # range starts at the section's recorded source line and runs to the
    # next section at the same or a shallower level (the document's end
    # when there is none), and its children are the sections nested
    # under it by heading level — the nesting is computed here because a
    # format's CoreModel may carry sections flat (Markdown) or nested
    # (AsciiDoc). Formats whose CoreModel records no source lines
    # (Markdown today) still produce the nested outline, with
    # document-wide ranges rather than guess at the text.
    module Symbols
      # LSP SymbolKind.Namespace (3) — the kind editors expect for a
      # section heading in the outline.
      SECTION_KIND = 3

      module_function

      # @param document [Ceradoc::CoreModel::Base] the CoreModel document
      # @param text [String] the source the ranges are measured in
      # @return [Array<Ceradoc::Lsp::Protocol::DocumentSymbol>] the
      #   outermost sections, children nested
      def build(document, text:)
        entries = section_entries(sections_of(document), text)
        nest(entries).map { |entry| to_symbol(entry) }
      end

      # The document's sections in pre-order: each section followed by
      # the sections under it.
      def sections_of(document)
        Array(document.children).flat_map do |child|
          next [] unless child.is_a?(Ceradoc::CoreModel::StructuralElement) && child.section?

          [child] + sections_of(child)
        end
      end

      # One work entry per section: the section, its range, and the
      # children collected while nesting.
      def section_entries(sections, text)
        ends = section_ends(sections)
        sections.each_with_index.map do |section, index|
          range = range_for(section, text, ends[index])
          {
            section: section,
            range: range,
            selection_range: selection_range_for(section, text, range),
            children: []
          }
        end
      end

      # Each section ends where the next section at the same or a
      # shallower level starts; nil means the document's end.
      def section_ends(sections)
        sections.each_with_index.map do |section, index|
          level = section.heading_level
          following = sections[(index + 1)..].find { |candidate| candidate.heading_level <= level }
          following && start_line_of(following)
        end
      end

      # Nest the flat pre-order entries by heading level: a section is
      # a child of the nearest preceding section one level shallower.
      def nest(entries)
        roots = []
        stack = [] # [level, entry] pairs of the current ancestors
        entries.each do |entry|
          level = entry[:section].heading_level
          stack.pop while stack.any? && stack.last[0] >= level
          target = stack.last ? stack.last[1][:children] : roots
          target << entry
          stack.push([level, entry])
        end
        roots
      end

      def to_symbol(entry)
        children = entry[:children].map { |child| to_symbol(child) }
        Protocol::DocumentSymbol.new(
          name: entry[:section].title.to_s,
          kind: SECTION_KIND,
          range: entry[:range],
          selection_range: entry[:selection_range],
          children: children.empty? ? nil : children
        )
      end

      # Zero-based line of the section's heading, when the format
      # transformer recorded one.
      def start_line_of(section)
        line = section.source_line
        line && [line - 1, 0].max
      end

      def range_for(section, text, end_line)
        start_line = start_line_of(section)
        return Text.whole_range(text) if start_line.nil?

        end_line = [end_line || Text.line_count(text), start_line].max
        Text.range(Text.position(start_line, 0), Text.position(end_line, 0))
      end

      # The heading line itself; the whole range when the format
      # records no position to narrow it to.
      def selection_range_for(section, text, range)
        start_line = start_line_of(section)
        return range if start_line.nil?

        Text.line_range(text, start_line)
      end
    end
  end
end
