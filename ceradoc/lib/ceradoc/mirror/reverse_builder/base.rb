# frozen_string_literal: true

module Ceradoc
  module Mirror
    module ReverseBuilder
      # Base class for all reverse builders. Subclasses register one or
      # more Mirror type strings via `registers` and implement `#build`.
      # Shared helpers (build_content, extract_text, apply_mark, ...) are
      # delegated to the context (a MirrorToCoreModel instance), keeping
      # each builder focused on the per-type mapping only (DRY).
      class Base
        attr_reader :context

        def initialize(context)
          @context = context
        end

        def build(_node)
          raise NotImplementedError,
                "#{self.class} must implement #build(node)"
        end

        # Shared helpers — all delegate to the context (DRY).
        def build_content(node) = context.build_content(node)
        def build_inline_children(node) = context.build_inline_children(node)
        def build_node(node)            = context.build_node(node)
        def extract_text(node)          = context.extract_text(node)
        def apply_mark(inner, mark)     = context.apply_mark(inner, mark)
        def inline_content(element)     = context.inline_content(element)

        # The typed inline children of a structural title. The Mirror node
        # carries the title as its plain string contract, so the reverse
        # side rebuilds the title run as a single text child; titles with
        # inline markup keep the flattened title text.
        def title_children_for(title)
          return [] if title.nil? || title.to_s.empty?

          [CoreModel::TextContent.new(text: title.to_s)]
        end

        class << self
          # DSL: declare which Mirror type strings this builder handles.
          # Multiple strings per builder are allowed (e.g. all JS
          # SECTION_TYPES route to the same SectionElement builder).
          def registers(*types)
            types.each { |t| ReverseBuilder.register(t, self) }
          end
        end
      end
    end
  end
end
