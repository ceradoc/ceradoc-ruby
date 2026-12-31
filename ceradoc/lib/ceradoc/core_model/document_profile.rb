# frozen_string_literal: true

module Ceradoc
  module CoreModel
    # Syntax-neutral document-profile labels (ceradoc-ruby#783).
    #
    # A document profile is the Metanorma flavour document scheme: the label
    # that says what a node means for downstream processing, whatever carrier
    # syntax the document arrived in. The label is assigned once, after the
    # parse → CoreModel transform, from the typed CoreModel the syntax spoke
    # already produced — a section's declared type or style, its conventional
    # heading, an admonition's annotation type, an example block — and rides
    # the CoreModel node as the typed `document_profile` attribute, so the
    # same construct carries the same label from AsciiDoc, Markdown or
    # Selagraph and survives the JSON, YAML and Mirror projections.
    module DocumentProfile
      # The labels a document profile assigns.
      LABELS = %w[bibliography note tip warning important caution example
                  scope terms clause annex foreword introduction preface
                  abstract glossary normref acknowledgements].freeze

      # Declared type/style/annotation spellings mapped to profile labels.
      STYLE_LABELS = {
        'bibliography' => 'bibliography',
        'references' => 'bibliography',
        'appendix' => 'annex',
        'annex' => 'annex',
        'abstract' => 'abstract',
        'glossary' => 'glossary',
        'glossary_and_definitions' => 'glossary',
        'preface' => 'preface',
        'introduction' => 'introduction',
        'foreword' => 'foreword',
        'acknowledgements' => 'acknowledgements',
        'acknowledgments' => 'acknowledgements',
        'normref' => 'normref',
        'normative_references' => 'normref',
        'scope' => 'scope',
        'terms' => 'terms',
        'terms_and_defs' => 'terms',
        'definitions' => 'terms',
        'clause' => 'clause',
        'example' => 'example',
        'note' => 'note',
        'tip' => 'tip',
        'warning' => 'warning',
        'important' => 'important',
        'caution' => 'caution'
      }.freeze

      # Conventional section headings and the label they state.
      HEADING_LABELS = Ractor.make_shareable(
        [
          [/\Aforeword\b/i, 'foreword'],
          [/\Aintroduction\b/i, 'introduction'],
          [/\Ascope\b/i, 'scope'],
          [/\Anormative references\b/i, 'normref'],
          [/\Aterms and definitions\b/i, 'terms'],
          [/\Aterms & definitions\b/i, 'terms'],
          [/\Aterms\z/i, 'terms'],
          [/\Abibliography\b/i, 'bibliography'],
          [/\Aannex\b/i, 'annex'],
          [/\Aappendix\b/i, 'annex']
        ].freeze
      )

      ADMONITION_TYPES = %w[note tip warning important caution].freeze

      class << self
        # Assign the document-profile label to every node of a parsed
        # CoreModel tree and return the tree. Idempotent.
        def assign!(node)
          walk(node) do |current|
            label = label_for(current)
            current.document_profile = label if label
          end
          node
        end

        # The profile label of one CoreModel node, or nil when the node has
        # no document-profile meaning.
        def label_for(node)
          case node
          when SectionElement then section_label(node)
          when AnnotationBlock then annotation_label(node)
          when ExampleBlock then 'example'
          when TypedBlock then typed_block_label(node)
          when Block then block_label(node)
          end
        end

        private

        def walk(node, &block)
          return unless node.is_a?(Base)

          yield node
          node.class.attributes.each_key do |name|
            next if name == :document_profile

            value = node.public_send(name)
            case value
            when Base then walk(value, &block)
            when Array then value.each { |child| walk(child, &block) }
            end
          end
        end

        def section_label(section)
          declared_section_label(section) || heading_label(section.title) ||
            heading_label(metadata_value(section, 'heading')) || 'clause'
        end

        # The label a section declares syntactically: an AsciiDoc section
        # style (`[bibliography]`, `[appendix]`, `[abstract]`, …) in its
        # attributes, or a Selagraph/LML semantic `type:` element attribute
        # (`type: iso-standard.section.scope`).
        def declared_section_label(section)
          style = metadata_value(section, 'style') || metadata_value(section, 'role')
          label = STYLE_LABELS[style.to_s.downcase]
          return label if label

          Array(section.element_attributes).each do |attribute|
            next unless attribute.name.to_s == 'type'

            label = style_label(attribute.value.to_s)
            return label if label
          end
          nil
        end

        # `iso-standard.section.scope` -> `scope`; `*.terms_and_defs` ->
        # `terms`; `iso-standard.section.annex` -> `annex`. A type segment
        # that is not a profile label contributes nothing.
        def style_label(type_name)
          segment = type_name.to_s.split('.').last.to_s.downcase
          STYLE_LABELS[segment] || STYLE_LABELS[segment.tr('-', '_')]
        end

        def heading_label(title)
          text = normalize_heading(title)
          return nil if text.empty?

          HEADING_LABELS.each do |pattern, label|
            return label if pattern.match?(text)
          end
          nil
        end

        # Strip section numbering and decoration before matching a
        # conventional heading: `1 Scope`, `4.1 Terms and definitions`,
        # `Annex A (informative)`, `Scope =`.
        def normalize_heading(title)
          title.to_s.strip
               .sub(/\A(?:[A-Z]?\d+(?:\.\d+)*\.?|[IVXLCDM]+\.)\s+/i, '')
               .sub(/\A[.=\-~\s]+/, '')
               .sub(/[.=\-~\s]+\z/, '')
        end

        def metadata_value(element, key)
          metadata = element.attributes
          return nil unless metadata.is_a?(Metadata)

          metadata[key]
        end

        def annotation_label(node)
          type = node.annotation_type.to_s.downcase
          ADMONITION_TYPES.include?(type) ? type : nil
        end

        def typed_block_label(block)
          type_name = block.type_name.to_s
          segment = type_name.split('.').last.to_s.downcase
          if segment == 'admonition'
            kind = Array(block.entries).find { |entry| entry.key.to_s == 'kind' }&.value.to_s.downcase
            return ADMONITION_TYPES.include?(kind) ? kind : 'note'
          end
          return STYLE_LABELS[segment] if STYLE_LABELS.key?(segment)
          return STYLE_LABELS[segment.tr('-', '_')] if STYLE_LABELS.key?(segment.tr('-', '_'))

          nil
        end

        # A generic Block whose block_semantic_type names a profile label
        # (`example`, `note`, a section role) carries that label.
        def block_label(block)
          semantic = block.block_semantic_type.to_s.downcase
          return nil if semantic.empty?

          STYLE_LABELS[semantic] || STYLE_LABELS[semantic.tr('-', '_')]
        end
      end
    end
  end
end
