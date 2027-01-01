# frozen_string_literal: true

module Ceradoc
  module CoreModel
    # Operations on mixed arrays of inline content (String /
    # InlineElement / CoreModel::Base). Single source of truth for text
    # extraction and edge cleanup, replacing parallel implementations
    # that previously lived in the HTML converters.
    #
    # No method here mutates its inputs — InlineElements are duplicated
    # via #with_content, Strings are replaced with new instances.
    module InlineContent
      class << self
        # Return a flat stream of structured {Ceradoc::CoreModel::InlineToken}
        # values for a mixed inline content value (String, TextContent,
        # InlineElement, table-cell/block children). Emphasis and other
        # containers emit an +open+ token, their nested tokens at
        # +depth + 1+, and a +close+ token; leaves carry kind, text and
        # source_line. The model is never mutated.
        #
        # @param content [Object] mixed inline content
        # @param depth [Integer] nesting depth for emitted tokens
        # @return [Array<Ceradoc::CoreModel::InlineToken>]
        def tokens_of(content, depth: 0)
          case content
          when nil
            []
          when String
            [text_token(content, depth)]
          when Array
            content.flat_map { |item| tokens_of(item, depth: depth) }
          when CoreModel::TextContent
            [text_token(content.text.to_s, depth, source_line: content.source_line)]
          when CoreModel::InlineElement
            inline_tokens(content, depth)
          when CoreModel::ChildrenContent
            content_tokens(content, depth)
          else
            [text_token(content.to_s, depth)]
          end
        end

        # Extract plain text from a mixed content value.
        #
        # nil → '' / String → itself / Array → text_of mapped + joined /
        # InlineElement → #content plus its nested_elements subtree /
        # StructuralElement → recurse on
        # #children / other Base → #content if String else #title.to_s /
        # anything else → #to_s.
        def text_of(content)
          return '' if content.nil?
          return content if content.is_a?(String)
          return text_of_one(content) unless content.is_a?(Array)

          content.map { |item| text_of_one(item) }.join
        end

        # Return a new array with leading whitespace stripped from the
        # first text-carrying item and trailing whitespace stripped from
        # the last. Inputs are not mutated. Non-Array inputs return
        # unchanged. If no item carries text, returns the input array
        # unchanged.
        def strip_edges(content)
          return content unless content.is_a?(Array)
          return content if content.empty?

          first_idx = content.index { |i| text_carrier?(i) }
          return content if first_idx.nil?

          last_idx = content.rindex { |i| text_carrier?(i) }

          content.map.with_index do |item, idx|
            next item unless text_carrier?(item)

            stripped = item_text(item)
            stripped = stripped.lstrip if idx == first_idx
            stripped = stripped.rstrip if idx == last_idx
            item.is_a?(String) ? stripped : item.with_content(stripped)
          end
        end

        private

        def text_of_one(item)
          case item
          when String then item
          when CoreModel::TextContent then item.text.to_s
          when CoreModel::InlineElement
            # The canonical inline shape carries the flat text in +content+;
            # +nested_elements+/+children+ hold the structured subtree. Fall
            # back to the subtree only for a legacy/partial node whose
            # +content+ is empty (ceradoc/ceradoc#372).
            content = item.content.to_s
            return content unless content.empty?

            nested = Array(item.nested_elements)
            nested = Array(item.children) if nested.empty?
            text_of(nested)
          when CoreModel::StructuralElement then text_of(Array(item.children))
          when CoreModel::Block
            item.children.is_a?(Array) && !item.children.empty? ? text_of(item.children) : item.content.to_s
          when CoreModel::Base
            item.content.is_a?(String) ? item.content : item.title.to_s
          else
            item.to_s
          end
        end

        def text_carrier?(item)
          item.is_a?(String) || item.is_a?(CoreModel::InlineElement)
        end

        def item_text(item)
          item.is_a?(String) ? item : item.content.to_s
        end

        def text_token(text, depth, source_line: nil)
          CoreModel::InlineToken.new(kind: 'text', role: CoreModel::InlineToken::ROLE_LEAF,
                                     text: text, source_line: source_line, depth: depth)
        end

        def inline_tokens(element, depth)
          kind = element.resolve_format_type || 'inline'
          nested = Array(element.children) + Array(element.nested_elements)
          return [leaf_element_token(element, kind, depth)] if nested.empty?

          open = element_token(element, kind, CoreModel::InlineToken::ROLE_OPEN, depth)
          inner = []
          inner << text_token(element.content.to_s, depth + 1) unless element.content.to_s.empty?
          inner.concat(nested.flat_map { |child| tokens_of(child, depth: depth + 1) })
          close = element_token(element, kind, CoreModel::InlineToken::ROLE_CLOSE, depth)
          [open, *inner, close]
        end

        def content_tokens(node, depth)
          children = Array(node.children)
          return children.flat_map { |child| tokens_of(child, depth: depth) } unless children.empty?

          content = node.content
          return [] if content.nil? || content.to_s.empty?

          [text_token(content.to_s, depth, source_line: node.source_line)]
        end

        def leaf_element_token(element, kind, depth)
          if %w[hard_line_break line_break].include?(kind)
            return element_token(element, kind, CoreModel::InlineToken::ROLE_LEAF, depth,
                                 text: kind == 'hard_line_break' ? "\n" : '')
          end

          element_token(element, kind, CoreModel::InlineToken::ROLE_LEAF, depth,
                        text: element.content.to_s)
        end

        def element_token(element, kind, role, depth, text: nil)
          CoreModel::InlineToken.new(
            kind: kind, role: role, text: text,
            source_line: element.source_line,
            format_type: element.format_type || element.resolve_format_type,
            target: element.target, stem_type: element.stem_type,
            constraint: element.constraint, depth: depth
          )
        end
      end
    end
  end
end
