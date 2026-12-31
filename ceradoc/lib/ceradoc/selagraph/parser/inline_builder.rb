# frozen_string_literal: true

module Ceradoc
  module Selagraph
    class Parser
      # Builds one inline model node from a raw capture.
      class InlineBuilder
        # Emphasis captures: the grammar captures the marked-up run as flat
        # text, so the run is re-parsed for nested markup (strictly shorter
        # input each time, so the recursion terminates).
        NESTED = {
          bold: Model::Bold, italic: Model::Italic, monospace: Model::Monospace,
          superscript: Model::Superscript, subscript: Model::Subscript
        }.freeze

        def initialize(node, parser)
          @node = node
          @parser = parser
          @kind, @body = node.first
        end

        def build
          case @kind
          when :text then Model::Text.new(text: slice(@body))
          when :interpolation
            # The `{ … }` padding spaces are not part of the reference.
            Model::Interpolation.new(path: slice_of(@body, :path).to_s.strip)
          when :insertion then Model::Insertion.new(target: slice_of(@body, :target))
          when :cross_reference_xref then Model::CrossReference.new(target: slice_of(@body, :target),
                                                                    style: 'xref')
          when :cross_reference_angle then Model::CrossReference.new(target: slice_of(@body, :target),
                                                                     style: 'angle')
          when :stem
            Model::Stem.new(stem_type: slice_of(@body, :stem_type), content: slice_of(@body, :content))
          when :footnote
            Model::Footnote.new(note_id: slice_of(@body, :id), content: slice_of(@body, :content))
          when :footnoteref
            Model::FootnoteReference.new(target: slice_of(@body, :target), content: slice_of(@body, :content))
          when :role_span
            Model::RoleSpan.new(role: slice_of(@body, :role), text: slice_of(@body, :text),
                                inlines: @parser.parse_inlines(slice_of(@body, :text)))
          when :link
            Model::Link.new(target: slice_of(@body, :target),
                            children: [Model::Text.new(text: slice_of(@body, :target))])
          when :entity then Model::Entity.new(name: slice_of(@body, :name))
          when :escape then Model::Escape.new(text: slice_of(@body, :text))
          when :hard_line_break then Model::Text.new(text: "\n")
          when :typed_inline then build_typed_inline(@body)
          else build_nested
          end
        end

        RAW_CONTENT_TYPES = %w[math.formula].freeze

        private

        # `{ type: math.formula, surface: asciimath | w_max }` — an edition 5
        # typed brace node. The head carries the type and its slots, the run
        # after the bar is content (parsed for nested markup and typed nodes;
        # formula source is raw math, so its braces are not markup).
        def build_typed_inline(body)
          type_name, fields = TypedHead.parse(slice_of(body, :head).to_s)
          content = slice_of(body, :content).to_s.strip
          Model::TypedNode.new(
            type_name: type_name,
            fields: fields,
            content: content,
            inlines: typed_inlines(type_name, content)
          )
        end

        def typed_inlines(type_name, content)
          return [] if RAW_CONTENT_TYPES.include?(type_name) || content.empty?

          @parser.parse_inlines(content)
        end

        def build_nested
          klass = NESTED[@kind]
          return nil unless klass

          text = slice_of(@body, :text)
          klass.new(children: @parser.parse_inlines(text))
        end

        def slice(node)
          return '' if node.nil?
          return node.to_s if node.is_a?(Parsanol::Slice)

          (node.is_a?(Hash) ? node.values.first : node).to_s
        end

        def slice_of(node, key)
          return nil unless node.is_a?(Hash) && node.key?(key)

          slice(node[key])
        end
      end
    end
  end
end
