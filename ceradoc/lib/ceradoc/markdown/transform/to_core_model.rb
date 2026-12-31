# frozen_string_literal: true

module Ceradoc
  module Markdown
    module Transform
      # Native-first adapter for Markdown format model -> CoreModel (#543).
      class ToCoreModel
        # A kramdown `{::comment}...{:/}` extension has no distinct
        # CoreModel class (it maps to CommentBlock); this raw-delimiter
        # marker records the kramdown spelling so the Markdown lane emits
        # the extension again instead of suppressing the comment (#801).
        COMMENT_EXTENSION_DELIMITER = '{::comment}'

        class << self
          def transform(model)
            return model.map { |item| transform(item) } if model.is_a?(Array)
            return nil if model.is_a?(Ceradoc::Markdown::AttributeList)
            return model unless model.is_a?(Ceradoc::Markdown::Base)

            core = Native.md_to_core_model(model)
            mark_comment_extensions(core, comment_extension_contents(model))
            normalize_list_item_text(core)
            core
          end

          private

          # Content of the kramdown comment extensions in the format
          # model, in document order.
          def comment_extension_contents(model)
            Traversal.collect(model, Ceradoc::Markdown::Extension)
                     .select { |ext| ext.name.to_s == 'comment' }
                     .map { |ext| ext.content.to_s }
          end

          def mark_comment_extensions(core, contents)
            return core if contents.empty?

            remaining = contents.tally
            Traversal.collect(core, Ceradoc::CoreModel::CommentBlock).each do |block|
              key = block.content.to_s
              next unless remaining[key].to_i.positive?

              remaining[key] -= 1
              block.delimiter_type = COMMENT_EXTENSION_DELIMITER
            end
            core
          end

          # `*\t...` leaves the tab inside the item's inline text while the
          # parser trims the item content; align the leading whitespace so
          # the item re-serializes to the same child text (#800).
          def normalize_list_item_text(core)
            Traversal.collect(core, Ceradoc::CoreModel::ListItem).each do |item|
              children = Array(item.children)
              next if children.empty?
              next unless children.all?(Ceradoc::CoreModel::TextContent)

              joined = children.map { |child| child.text.to_s }.join
              content = item.content.to_s
              next if joined == content

              trimmed = joined.sub(/\A[ \t]+/, '')
              next unless trimmed == content

              trim_leading_whitespace(children, joined.length - trimmed.length)
            end
            core
          end

          def trim_leading_whitespace(children, excess)
            remaining = excess
            children.each do |child|
              break if remaining.zero?

              text = child.text.to_s
              take = [remaining, text.length].min
              child.text = text[take..].to_s
              remaining -= take
            end
          end
        end
      end
    end
  end
end
