# frozen_string_literal: true

module Ceradoc
  module Selagraph
    # The vocabulary an interpretive document works against: the semantic
    # types, metadata groups and function signatures declared by its
    # `module` blocks (and by any modules supplied to evaluation).
    #
    # The table is immutable and shareable — every string, array and entry
    # is frozen — so the same Vocabulary may be handed to a Ractor.
    class Vocabulary
      # One slot of a semantic type — a declared attribute of an LML class
      # imported with `use <module> from "<path>"` and a Selagraph slot
      # declaration reach the same entry, so describe and validation read one
      # slot table.
      class SlotEntry
        attr_reader :name, :type, :min, :max, :values, :default, :pattern

        def initialize(name:, type: nil, min: '0', max: '1', values: [],
                       default: nil, pattern: nil)
          @name = name
          @type = type
          @min = min
          @max = max
          @values = values
          @default = default
          @pattern = pattern
          freeze
        end

        def required?
          min.to_s.to_i.positive?
        end

        def collection?
          max.to_s == '*' || max.to_s.to_i > 1
        end

        # `location: String[1..1]` plus the constraints the schema declares.
        def describe
          text = "#{name}: #{type}[#{min}..#{max}]"
          text << " values: #{values.join(', ')}" unless values.empty?
          text << " default: #{default}" unless default.nil?
          text << " pattern: #{pattern}" if pattern
          text.freeze
        end
      end

      # A declared semantic type, qualified by its module
      # (`iso-standard.clause`).
      class TypeEntry
        attr_reader :qualified_name, :module_name, :name, :extends, :requires, :allows, :title_mode,
                    :slots

        def initialize(qualified_name:, module_name:, name:, extends: nil, requires: [],
                       allows: [], title_mode: nil, slots: [])
          @qualified_name = qualified_name
          @module_name = module_name
          @name = name
          @extends = extends
          @requires = requires
          @allows = allows
          @title_mode = title_mode
          @slots = slots.freeze
          freeze
        end

        # The names of the types this type inherits from, itself first. A
        # parent is written either qualified (`m.section`) or as a sibling
        # of the declaration (`section`).
        def chain(vocabulary)
          names = []
          entry = self
          while entry && !names.include?(entry.qualified_name)
            names << entry.qualified_name
            entry = vocabulary.resolve(entry.extends, entry.module_name)
          end
          names
        end

        # Every `allows:` slot along the inheritance chain.
        def allowed_slots(vocabulary)
          chain(vocabulary).filter_map { |name| vocabulary.type(name) }
                           .flat_map(&:allows).uniq
        end
      end

      # A declared module and the qualified names it contributes.
      class ModuleEntry
        attr_reader :name, :types, :metas, :functions

        def initialize(name:, types: [], metas: [], functions: [])
          @name = name
          @types = types
          @metas = metas
          @functions = functions
          freeze
        end
      end

      # A declared function signature. +body+ holds the body's source lines
      # when the declaration carries a body (`fn name(...) -> type { … }`),
      # and nil for a signature-only declaration. The lines are frozen
      # strings so the entry stays shareable.
      class FunctionEntry
        attr_reader :qualified_name, :module_name, :name, :params, :result, :body

        def initialize(qualified_name:, module_name:, name:, params: [], result: nil,
                       body: nil)
          @qualified_name = qualified_name
          @module_name = module_name
          @name = name
          @params = params
          @result = result
          @body = body
          freeze
        end
      end

      # A declared metadata group: its qualified name and the field names it
      # declares (`module.group` -> [field, ...]).
      class MetaEntry
        attr_reader :qualified_name, :module_name, :name, :fields

        def initialize(qualified_name:, module_name:, name:, fields: [])
          @qualified_name = qualified_name
          @module_name = module_name
          @name = name
          @fields = fields
          freeze
        end
      end

      class << self
        def empty
          new(types: {}.freeze, modules: {}.freeze, functions: {}.freeze, metas: {}.freeze)
        end

        # Build the table from model declarations and imported schemas.
        # Returns a frozen, shareable Vocabulary. +functions+ are
        # document-local function declarations (top-level `fn` statements)
        # registered under their bare names; module functions are read off
        # their ModuleDeclaration.
        def build(declarations, imported: [], functions: [])
          types = {}
          modules = {}
          function_entries = {}
          metas = {}
          Array(declarations).each do |declaration|
            collect_declaration(declaration, types, modules, function_entries, metas)
          end
          Array(functions).each do |function|
            next unless function.is_a?(Model::FunctionDeclaration)

            name = freeze_string(function.name)
            function_entries[name] = function_entry(name, nil, function)
          end
          Array(imported).each do |schema|
            collect_import(schema, types, modules)
          end
          new(types: sorted(types), modules: sorted(modules),
              functions: sorted(function_entries), metas: sorted(metas))
        end

        # The `module` declarations of a document plus any modules passed in
        # (a ModuleDeclaration, a Document, or Selagraph source text).
        def declarations_from(document, modules = [])
          declarations =
            if document.is_a?(Model::Document)
              Tree.collect(document, Model::ModuleDeclaration)
            else
              []
            end
          declarations + Array(modules).flat_map { |item| module_declarations_of(item) }
        end

        # The document-local (top-level) function declarations of a document.
        def functions_from(document)
          return [] unless document.is_a?(Model::Document)

          Tree.collect(document, Model::FunctionDeclaration)
        end

        # The vocabulary of a document and the modules supplied alongside it.
        def for_document(document, modules: [])
          build(declarations_from(document, modules), functions: functions_from(document))
        end

        private

        def module_declarations_of(item)
          case item
          when Model::ModuleDeclaration then [item]
          when Model::Document then Tree.collect(item, Model::ModuleDeclaration)
          when String then Tree.collect(Ceradoc::Selagraph.parse(item), Model::ModuleDeclaration)
          else
            raise ArgumentError, "Cannot read a Selagraph module from #{item.class}"
          end
        end

        # An imported schema (an LML module) contributes its classes as the
        # module's semantic types; the entries are the same TypeEntry shape a
        # declared module contributes.
        def collect_import(schema, types, modules)
          module_name = freeze_string(schema.module_name)
          type_names = Array(schema.types).map do |entry|
            types[entry.qualified_name] = entry
            entry.qualified_name
          end
          modules[module_name] = ModuleEntry.new(
            name: module_name,
            types: type_names.freeze,
            metas: [].freeze,
            functions: [].freeze
          )
        end

        def collect_declaration(declaration, types, modules, functions, metas)
          module_name = freeze_string(declaration.name)
          type_names = []
          function_names = []
          meta_names = []
          Array(declaration.types).each do |type|
            qualified = freeze_string([module_name, type.name].join('.'))
            types[qualified] = type_entry(qualified, module_name, type)
            type_names << qualified
          end
          Array(declaration.metas).each do |meta|
            qualified = freeze_string([module_name, meta.name].join('.'))
            metas[qualified] = meta_entry(qualified, module_name, meta)
            meta_names << qualified
          end
          Array(declaration.functions).each do |function|
            qualified = freeze_string([module_name, function.name].join('.'))
            functions[qualified] = function_entry(qualified, module_name, function)
            function_names << qualified
          end
          modules[module_name] = ModuleEntry.new(
            name: module_name,
            types: type_names.freeze,
            metas: meta_names.freeze,
            functions: function_names.freeze
          )
        end

        def meta_entry(qualified, module_name, meta)
          MetaEntry.new(
            qualified_name: qualified,
            module_name: module_name,
            name: freeze_string(meta.name),
            fields: freeze_strings(Array(meta.fields).map(&:name))
          )
        end

        def type_entry(qualified, module_name, type)
          TypeEntry.new(
            qualified_name: qualified,
            module_name: module_name,
            name: freeze_string(type.name),
            extends: freeze_string(type.extends),
            requires: freeze_strings(type.requires),
            allows: freeze_strings(type.allows),
            title_mode: freeze_string(type.title_mode)
          )
        end

        def function_entry(qualified, module_name, function)
          params = Array(function.params).map do |param|
            [freeze_string(param.name), freeze_string(param.type)].freeze
          end
          FunctionEntry.new(
            qualified_name: qualified,
            module_name: module_name,
            name: freeze_string(function.name),
            params: params.freeze,
            result: freeze_string(function.result),
            body: function_body(function)
          )
        end

        # The frozen source lines of a function's body, or nil when the
        # declaration is a signature only.
        def function_body(function)
          return nil if function.source.nil?

          source = function.source.to_s
          lines = if function.multiline
                    source.split("\n")
                  else
                    (source.empty? ? [] : [source])
                  end
          lines.map { |line| freeze_string(line) }.freeze
        end

        def freeze_string(value)
          return nil if value.nil?

          value.to_s.dup.freeze
        end

        def freeze_strings(values)
          Array(values).map { |value| freeze_string(value) }.freeze
        end

        def sorted(hash)
          hash.keys.sort.each_with_object({}) { |key, out| out[key] = hash[key] }.freeze
        end
      end

      attr_reader :types, :modules, :functions, :metas

      def initialize(types:, modules:, functions:, metas: {})
        @types = types
        @modules = modules
        @functions = functions
        @metas = metas
        freeze
      end

      def type_names
        @types.keys
      end

      def module_names
        @modules.keys
      end

      def function_names
        @functions.keys
      end

      def type(qualified_name)
        @types[qualified_name.to_s]
      end

      def type?(qualified_name)
        @types.key?(qualified_name.to_s)
      end

      # Resolve a type reference as written in a declaration: a qualified
      # name (`m.section`), or a sibling of the referencing declaration
      # (`section` inside module `m`).
      def resolve(name, module_name = nil)
        return nil if name.nil?

        key = name.to_s
        return @types[key] if @types.key?(key)
        return nil if module_name.nil?

        @types["#{module_name}.#{key}"]
      end

      def module(module_name)
        @modules[module_name.to_s]
      end

      def module?(module_name)
        @modules.key?(module_name.to_s)
      end

      def function(qualified_name)
        @functions[qualified_name.to_s]
      end

      # The declared metadata group +qualified_name+ (`module.group`), or nil.
      def meta(qualified_name)
        @metas[qualified_name.to_s]
      end

      # `module.group` -> the group's declared field names.
      def meta_groups
        @metas.transform_values(&:fields)
      end

      # A generic Validation schema driven by this vocabulary: validating a
      # Selagraph document checks every typed section against its declared
      # type's title, required slots and allowed content.
      def validation_schema
        checker = Conformance.new(self)
        Ceradoc::Validation::Schema.define do
          rule(:schema_violation) do |document|
            checker.violations(document).map(&:message)
          end
        end
      end

      # Validate a Selagraph document through the shared Validation
      # subsystem; returns a {Ceradoc::Validation::Result}.
      def validate(document)
        validation_schema.validate(document)
      end

      # A deterministic description of a declared type, or nil when the
      # vocabulary does not declare it.
      def describe(qualified_name)
        entry = type(qualified_name)
        return nil if entry.nil?

        parts = []
        parts << "requires: #{entry.requires.join(', ')}" unless entry.requires.empty?
        parts << "allows: #{entry.allows.join(', ')}" unless entry.allows.empty?
        parts << "title: #{entry.title_mode}" if entry.title_mode
        slots = entry.slots.map(&:describe).join('; ')
        parts << "slots: #{slots}" unless slots.empty?
        head = "type #{entry.qualified_name}"
        head << " extends #{entry.extends}" if entry.extends
        parts.empty? ? head : "#{head}; #{parts.join('; ')}"
      end
    end
  end
end
