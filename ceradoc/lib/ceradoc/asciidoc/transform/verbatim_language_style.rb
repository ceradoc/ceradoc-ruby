# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Transform
      # PINNED-ENGINE WORKAROUND — temporary, and tracked by the engine pin.
      #
      # The ceradoc-rs revision this gem pins parses a verbatim block whose
      # block header carries a style and a language (`[source,asciidoc]` on a
      # `++++` pass block or a `....` literal block) into a CoreModel node
      # with `language` set and the same value repeated in
      # `element_attributes` as `positional: asciidoc`, while discarding the
      # leading style. FromCoreModel then rebuilds the attribute list from
      # the surviving positional alone and writes `[asciidoc]`, which
      # reparses as a one-positional attribute list: the language and the
      # positional element attribute are both lost (ceradoc-ruby#799).
      #
      # Until the pinned engine keeps the leading style on the CoreModel node,
      # restore it on a copy before serialization so FromCoreModel emits
      # `[source,asciidoc]`. That form reparses to the same CoreModel the
      # source produced (language plus the repeated positional), so the
      # canonical form is a fixed point. The rewrite is copy-on-write, so the
      # caller's tree is never mutated.
      #
      # DELETE this module, its two transform call sites
      # ({Ceradoc::AsciiDoc.serialize} and {FromCoreModel.transform}) once the
      # pinned engine round-trips this attribute list.
      module VerbatimLanguageStyle
        # The standard style for a language-carrying verbatim block; any
        # non-stem style reparses to the same CoreModel here, and `source`
        # matches the spelling the fixture uses.
        STYLE = 'source'
        private_constant :STYLE

        module_function

        # @param root [Ceradoc::CoreModel::Base]
        # @return [Ceradoc::CoreModel::Base] the same tree with the leading
        #   style restored on matching verbatim blocks; the original object
        #   when nothing changed
        def apply(root)
          rewrite(root)
        end

        def rewrite(node)
          return node unless node.is_a?(Ceradoc::CoreModel::Base)

          restore = restore_style?(node)
          overrides = {}
          node.class.attributes.each do |name, attribute|
            if model_typed?(attribute)
              value = node.public_send(name)
              rewritten = rewrite_value(value)
              overrides[name] = rewritten unless rewritten.equal?(value)
            elsif restore && name == :block_semantic_type
              overrides[name] = STYLE
            end
          end
          rebuild(node, overrides)
        end

        def rewrite_value(value)
          case value
          when Array
            rewritten = value.map { |item| rewrite_value(item) }
            unchanged?(rewritten, value) ? value : rewritten
          when Ceradoc::CoreModel::Base
            rewrite(value)
          else
            value
          end
        end

        # A PassBlock or LiteralBlock whose core attributes carry both a
        # `language` and the same value as a positional element attribute,
        # with no `block_semantic_type` naming the discarded style.
        def restore_style?(node)
          case node
          when Ceradoc::CoreModel::PassBlock, Ceradoc::CoreModel::LiteralBlock
            semantic = node.block_semantic_type
            return false unless semantic.nil? || semantic.empty?

            language = node.language
            return false if language.nil? || language.empty?

            Array(node.element_attributes).any? do |attribute|
              attribute.is_a?(Ceradoc::CoreModel::ElementAttribute) &&
                attribute.name == 'positional' && attribute.value == language
            end
          else
            false
          end
        end

        # Only model-typed attributes can hold nested CoreModel nodes.
        # Reading other attributes is skipped on purpose: some derive and
        # cache themselves on read (e.g. +edges+).
        def model_typed?(attribute)
          type = attribute.type
          type.is_a?(Class) && type <= Ceradoc::CoreModel::Base
        end

        def rebuild(node, overrides)
          return node if overrides.empty?

          node.dup.tap do |copy|
            overrides.each { |name, value| copy.public_send("#{name}=", value) }
          end
        end

        def unchanged?(rewritten, original)
          rewritten.each_with_index.all? { |item, index| item.equal?(original[index]) }
        end
      end
    end
  end
end
