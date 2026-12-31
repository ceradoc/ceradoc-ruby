# frozen_string_literal: true

module Ceradoc
  module Selagraph
    # Checks a document against the semantic types a vocabulary declares —
    # the one place the declared-type schema is enforced. The evaluator
    # reports findings as diagnostics, the Validation schema as validation
    # errors and the Lint rule as lint diagnostics, so all three share one
    # implementation of the rule.
    class Conformance
      Violation = Struct.new(:message, :path, keyword_init: true)

      # Nodes that are program rather than content when a section is checked
      # against its declared type.
      PROGRAM_NODES = [Model::Attribute, Model::RuleDeclaration, Model::AssertStatement,
                       Model::ModuleDeclaration, Model::ModuleImport, Model::Anchor,
                       Model::DocumentAttribute, Model::Preamble, Model::ModeDirective,
                       Model::FunctionDeclaration].freeze

      # The slot name of each content node class, as a type's `allows:` list
      # spells it.
      CONTENT_KINDS = {
        Model::Section => 'section', Model::Paragraph => 'paragraph', Model::List => 'list',
        Model::Table => 'table', Model::Image => 'image', Model::Term => 'term',
        Model::Definition => 'definition', Model::Admonition => 'admonition',
        Model::DelimitedBlock => 'block', Model::Bibliography => 'bibliography',
        Model::ReviewAnnotation => 'annotation'
      }.freeze

      def initialize(vocabulary)
        @vocabulary = vocabulary
      end

      # Every section typed with a declared type is checked against its
      # title requirement and the content its type allows and requires.
      def violations(document)
        out = []
        Tree.collect(document, Model::Section).each do |section|
          type = @vocabulary.type(section.semantic_type.to_s)
          next if type.nil?

          check_title(section, type, out)
          check_requires(section, type, out)
          check_allows(section, type, out)
        end
        out
      end

      private

      # A title is required when the type says `title: required` or lists
      # `title` under `requires:`; `title: none` forbids one.
      def check_title(section, type, out)
        title = section.title.to_s.strip
        title = section.declared_title.to_s.strip if title.empty?
        required = type.title_mode == 'required' || Array(type.requires).include?('title')
        if required && title.empty?
          out << Violation.new(message: "#{type.qualified_name} requires a title")
        elsif type.title_mode == 'none' && !title.empty?
          out << Violation.new(message: "#{type.qualified_name} allows no title")
        end
      end

      def check_requires(section, type, out)
        Array(type.requires).each do |slot|
          next if slot == 'title'
          next if content_kinds(section).include?(slot)

          out << Violation.new(message: "#{type.qualified_name} requires #{slot}")
        end
      end

      def check_allows(section, type, out)
        slots = type.allowed_slots(@vocabulary)
        return if slots.empty?

        content_kinds(section).each do |kind|
          next if slots.include?(kind)

          out << Violation.new(message: "#{type.qualified_name} does not allow #{kind}")
        end
      end

      # The content kinds of a section's direct children, in order. Attribute
      # lines and interpretive declarations are program, not content.
      def content_kinds(section)
        Array(section.blocks).reject { |block| PROGRAM_NODES.any? { |klass| block.is_a?(klass) } }
                             .map { |block| content_kind(block) }
      end

      def content_kind(node)
        CONTENT_KINDS.each { |klass, kind| return kind if node.is_a?(klass) }

        node.model_type.to_s.downcase
      end
    end
  end
end
