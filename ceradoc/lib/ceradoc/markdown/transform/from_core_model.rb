# frozen_string_literal: true

module Ceradoc
  module Markdown
    module Transform
      # Native-first adapter for CoreModel -> Markdown format model (#543).
      class FromCoreModel
        # Line starts the Markdown block grammar reads as a paragraph
        # interrupt (`paragraph_interrupt` in the grammar): continuing a
        # paragraph with one of these makes the re-parse open a new block.
        PARAGRAPH_INTERRUPT_STARTS = [
          /\A {0,3}\#{1,6}(?!#)(?:[ \t]|\z)/, # ATX heading
          /\A {0,3}(?:-[ \t]*){3,}\z/, # thematic break
          /\A {0,3}(?:_[ \t]*){3,}\z/,
          /\A {0,3}(?:\*[ \t]*){3,}\z/,
          /\A {0,3}(?:`{3,}|~{3,})/, # fenced code
          /\A {0,3}>/, # block quote
          /\A {0,3}\{::/, # kramdown extension
          /\A {0,3}\{[ \t]*:?[.#]/, # IAL (class / id)
          /\A {0,3}\{[ \t]*:?[ \t]*[A-Za-z0-9_-]+[ \t]*[=:]/, # IAL / ALD key
          /\A {0,3}:{3}/, # ::: extension block
          /\A {0,3}[-*+] +/, # unordered list marker
          /\A {0,3}[1-9][0-9]*[.)] +/, # ordered list marker
          /\A {0,3}: +/ # definition marker
        ].freeze
        PARAGRAPH_CONTINUATION_INDENT = '    '

        class << self
          def transform(core_model)
            return core_model.map { |item| transform(item) } if core_model.is_a?(Array)

            result = Native.md_from_core_model(core_model)
            restore_definition_inlines(result, core_model)
            result = restore_extension_comments(result, core_model)
            protect_paragraph_continuations(result)
            result
          end

          private

          def restore_definition_inlines(md_model, core_model)
            core_lists = Traversal.collect(core_model, Ceradoc::CoreModel::DefinitionList)
            md_lists = Traversal.collect(md_model, Ceradoc::Markdown::DefinitionList)
            core_lists.zip(md_lists).each do |core_list, md_list|
              next unless core_list && md_list

              core_items = Array(core_list.items)
              md_terms = Array(md_list.items)
              pos = 0
              core_items.each do |item|
                terms = Array(item.terms)
                terms = [item.term.to_s] if terms.empty?
                term_children = Array(item.term_children)
                definition_children = Array(item.definition_children)
                # The item's rich children describe its primary term
                # (`term`, i.e. `terms.first`): a shared-`<dd>` item carries
                # one rich form, not one per term — the same reading the
                # mirror handler makes (Handlers::DefinitionList#build_term_node).
                # A Markdown term the engine expanded for a later entry
                # therefore keeps the text the engine gave it.
                terms.each_with_index do |_term, index|
                  md_term = md_terms[pos]
                  pos += 1
                  next unless md_term

                  assign_terms = index.zero? && term_children.any? &&
                                 Array(md_term.text_children).empty?
                  md_term.text_children = term_children.map { |child| convert_child(child) } if assign_terms
                  next if definition_children.empty?

                  first_def = Array(md_term.definitions).first
                  next unless first_def && Array(first_def.inline_content).empty?

                  first_def.inline_content = definition_children.map { |child| convert_child(child) }
                end
              end
            end
          end

          # A kramdown `{::comment}` block keeps its extension spelling on
          # the way back to Markdown, so the re-parse yields the same
          # CommentBlock instead of the comment-suppression policy dropping
          # it (#801).
          def restore_extension_comments(md_model, core_model)
            blocks = Traversal.collect(core_model, Ceradoc::CoreModel::CommentBlock)
            marked = blocks.select do |block|
              block.delimiter_type == ToCoreModel::COMMENT_EXTENSION_DELIMITER
            end
            return md_model if marked.empty?

            remaining = marked.map { |block| block.content.to_s }.tally
            replacements = {}.compare_by_identity
            Traversal.collect(md_model, Ceradoc::Markdown::Comment).each do |comment|
              key = comment.text.to_s
              next unless remaining[key].to_i.positive?

              remaining[key] -= 1
              replacements[comment] = Ceradoc::Markdown::Extension.new(name: 'comment', content: key)
            end
            return md_model if replacements.empty?

            replace_nodes(md_model, replacements)
          end

          # Swap nodes in place, returning the (possibly new) root.
          def replace_nodes(node, replacements)
            return replacements[node] if replacements.key?(node)

            if node.is_a?(Array)
              changed = false
              out = node.map do |item|
                replaced = replace_nodes(item, replacements)
                changed = true unless replaced.equal?(item)
                replaced
              end
              return changed ? out : node
            end
            return node unless node.is_a?(Lutaml::Model::Serializable)

            node.class.attributes.each_key do |name|
              value = node.public_send(name)
              next unless value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)

              replaced = replace_nodes(value, replacements)
              node.public_send(:"#{name}=", replaced) unless replaced.equal?(value)
            end
            node
          end

          # The parser strips a paragraph continuation line's indentation;
          # the canonical form has to put it back on a line that would
          # otherwise open a new block on re-parse (#800, #802).
          def protect_paragraph_continuations(md_model)
            Traversal.collect(md_model, Ceradoc::Markdown::Paragraph).each do |paragraph|
              next unless Array(paragraph.children).empty?

              text = paragraph.text
              next if text.nil? || !text.include?("\n")

              protected_text = protect_lines(text)
              paragraph.text = protected_text unless protected_text == text
            end
            md_model
          end

          def protect_lines(text)
            lines = text.split("\n", -1)
            (1...lines.length).each do |index|
              line = lines[index]
              next unless PARAGRAPH_INTERRUPT_STARTS.any? { |pattern| pattern.match?(line) }

              lines[index] = "#{PARAGRAPH_CONTINUATION_INDENT}#{line}"
            end
            lines.join("\n")
          end

          def convert_child(child)
            converted = child.is_a?(String) ? child : Native.md_from_core_model(child)
            # A plain text run reaches this transform as a bare String both
            # ways: a String CoreModel child, and an Inline TextContent node
            # (Native.md_from_core_model parses the engine's JSON string
            # result). text_children/inline_content are declared as
            # Ceradoc::Markdown::Base collections, and a bare String there
            # raises Lutaml::Model::IncorrectModelError on to_json — so the
            # text run is wrapped in the typed Text node (#610).
            return converted unless converted.is_a?(String)

            Ceradoc::Markdown::Text.new(content: converted)
          end
        end
      end
    end
  end
end
