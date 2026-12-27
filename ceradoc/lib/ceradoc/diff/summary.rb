# frozen_string_literal: true

module Ceradoc
  module Diff
    # The human text of an element for a {Change}: its title where it has
    # one, else its display text, else the text of its first container
    # children — whitespace-collapsed and bounded. Empty for structure
    # that carries no text at all.
    module Summary
      MAX_LENGTH = 80
      MAX_CHILDREN = 3

      module_function

      # @param element [CoreModel::Base]
      # @return [String]
      def call(element)
        return '' if element.nil?

        text = text_of(element).to_s.gsub(/\s+/, ' ').strip
        text.length > MAX_LENGTH ? "#{text[0, MAX_LENGTH]}…" : text
      end

      def text_of(element)
        return element.to_s unless element.is_a?(CoreModel::Base)

        title = element.title.to_s.strip
        return title unless title.empty?

        text = element.display_text.to_s.strip
        return text unless text.empty?

        Slots.children(element).first(MAX_CHILDREN)
             .map { |child| call(child) }.reject(&:empty?).join(' | ')
      end
    end
  end
end
