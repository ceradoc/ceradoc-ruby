# frozen_string_literal: true

module Ceradoc
  module Selagraph
    # Structural type checking for declared function parameters and results.
    #
    # A value matches a type name structurally: primitive types name the
    # result algebra's kinds (`string`, `integer`/`number`, `boolean`,
    # `list`, `node`/`block` and the model content kinds), an enumeration
    # `a|b` lists the scalar values it admits, and a declared semantic type
    # (`module.type` or a lexical sibling) matches a node typed by that type
    # or a type that extends it. A name the vocabulary does not declare is
    # not held against the value.
    module TypeCheck
      PRIMITIVE_CLASSES = {
        'section' => Model::Section,
        'paragraph' => Model::Paragraph,
        'table' => Model::Table,
        'term' => Model::Term,
        'admonition' => Model::Admonition,
        'definition' => Model::Definition,
        'bibliography' => Model::Bibliography,
        'image' => Model::Image,
        'annotation' => Model::ReviewAnnotation
      }.freeze

      module_function

      def match?(value, type_name, vocabulary, module_name: nil)
        type = type_name.to_s.strip
        return true if type.empty? || type == 'any'
        return enumeration_match?(value, type) if type.include?('|')

        verdict = primitive_match(value, type, vocabulary)
        return verdict unless verdict.nil?

        declared_match?(value, type, vocabulary, module_name)
      end

      def enumeration_match?(value, type)
        return false unless value.scalar?

        type.split('|').map(&:strip).include?(value.to_s)
      end

      # nil means "not a primitive type name"; true/false is the verdict.
      def primitive_match(value, type, vocabulary)
        case type
        when 'string', 'text' then value.scalar? && value.data.is_a?(String)
        when 'integer', 'int' then value.scalar? && value.data.is_a?(Integer)
        when 'number', 'float', 'decimal', 'quantity'
          value.scalar? && value.data.is_a?(Numeric)
        when 'boolean', 'bool' then value.scalar? && [true, false].include?(value.data)
        when 'nil' then value.empty? || (value.scalar? && value.data.nil?)
        when 'list' then list_value?(value)
        when 'node', 'block' then value.node?
        when *PRIMITIVE_CLASSES.keys
          value.node? && value.data.is_a?(PRIMITIVE_CLASSES.fetch(type))
        else
          return nil if vocabulary.type?(type) || vocabulary.resolve(type, nil)

          true
        end
      end

      def list_value?(value)
        value.list? || (value.node? && value.data.is_a?(Model::List))
      end

      # A node typed with a declared type, or a type extending it.
      def declared_match?(value, type, vocabulary, module_name)
        entry = vocabulary.type(type) || vocabulary.resolve(type, module_name)
        return true if entry.nil?
        return false unless value.node?

        semantic = semantic_type_of(value.data)
        return false if semantic.empty?

        type_entry = vocabulary.type(semantic)
        if type_entry
          type_entry.chain(vocabulary).include?(entry.qualified_name)
        else
          semantic == entry.qualified_name
        end
      end

      def semantic_type_of(node)
        node.is_a?(Model::Base) ? node.semantic_type.to_s : ''
      end
    end
  end
end
