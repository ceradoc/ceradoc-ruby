# frozen_string_literal: true

module Ceradoc
  module Html
    module TagMapping
      # Element → tag mapping, read from the shared convention table (#804).
      ELEMENT_TO_TAG = Ceradoc::Conventions.default_registry
                                           .fetch(:html, :tags)

      ELEMENT_CSS_CLASS = {
        example: 'example',
        sidebar: 'sidebar',
        literal: 'literal',
        stem: 'stem',
        term: 'term'
      }.freeze

      def self.tag_for(element_type)
        return 'div' if element_type.nil?

        key = element_type.is_a?(Symbol) ? element_type : element_type.to_sym
        ELEMENT_TO_TAG[key] || 'div'
      end

      def self.css_class_for(element_type)
        return nil if element_type.nil?

        key = element_type.is_a?(Symbol) ? element_type : element_type.to_sym
        ELEMENT_CSS_CLASS[key]
      end
    end
  end
end
