# frozen_string_literal: true

require 'json'

module Ceradoc
  module Selagraph
    # An LML model schema imported with `use <module> from "<path>"`.
    #
    # The schema is loaded and compiled by the engine —
    # `Ceradoc::Native.lml_import` (lutaml-rs's `LmlRuntime`; no LML reader
    # lives in this lane) — and its resolved vocabulary table is translated
    # into the module's semantic types and slots: the same
    # {Vocabulary::TypeEntry} entries a module declared in Selagraph
    # contributes, so the processing and interpretive modes resolve one table
    # (edition 4, Model schema import).
    #
    # A class of the schema is a semantic type whose kind segment is the LML
    # name with its case boundaries written as hyphens (`class IsoIdentifier`
    # contributes `iso-identifier`), qualified by the module name in the
    # `use`; a class attribute is that type's slot with its multiplicity,
    # admitted values, default and pattern.
    class ImportedSchema
      # The `format` discriminator of the engine's vocabulary table.
      VOCABULARY_FORMAT = 'ceradoc.lml.vocabulary/1'

      attr_reader :module_name, :path, :model_name, :versions, :types, :table_json

      # Build from the engine's vocabulary table JSON for the module named in
      # the `use` clause.
      def self.from_table(module_name:, path:, table_json:)
        table = JSON.parse(table_json)
        valid = table['format'] == VOCABULARY_FORMAT && table['classes'].is_a?(Array)
        raise ArgumentError, 'not an LML vocabulary table' unless valid

        new(module_name: module_name, path: path, table: table, table_json: table_json)
      end

      # The kind segment of an LML class name: its case boundaries written as
      # hyphens, lower case (`Ceramic` -> `ceramic`, `IsoIdentifier` ->
      # `iso-identifier`).
      def self.kind_segment(name)
        name.to_s
            .gsub(/([A-Z]+)([A-Z][a-z])/, '\1-\2')
            .gsub(/([a-z0-9])([A-Z])/, '\1-\2')
            .downcase
      end

      def initialize(module_name:, path:, table:, table_json: JSON.generate(table))
        @module_name = module_name.to_s.dup.freeze
        @path = path.to_s.dup.freeze
        @table_json = table_json.to_s.dup.freeze
        model_name = table['model']
        @model_name = model_name.nil? ? nil : model_name.to_s.dup.freeze
        @versions = (table['versions'] || {}).transform_values { |version| version.to_s.freeze }.freeze
        classes = Array(table['classes'])
        @types = classes.map { |klass| type_entry(klass) }.freeze
        @class_names = classes.each_with_object({}) do |klass, map|
          segment = self.class.kind_segment(klass['name'])
          map["#{@module_name}.#{segment}"] = klass['name'].to_s.freeze
        end.freeze
        freeze
      end

      # The LML class a qualified type name fills (e.g. `ceramics.ceramic`
      # → `Ceramic`), or nil when the schema has no such class.
      def class_name_for(type_name)
        @class_names[type_name.to_s]
      end

      # The model version the schema declares (`models Ceramics version
      # "1.0.0"`), or nil when it declares none.
      def model_version
        @versions[@model_name] || @versions.values.first
      end

      private

      def type_entry(klass)
        segment = self.class.kind_segment(klass['name'])
        Vocabulary::TypeEntry.new(
          qualified_name: "#{@module_name}.#{segment}".freeze,
          module_name: @module_name,
          name: segment.freeze,
          extends: klass['parent'] && self.class.kind_segment(klass['parent']).freeze,
          requires: [].freeze,
          allows: [].freeze,
          title_mode: nil,
          slots: Array(klass['attributes']).map { |attribute| slot_entry(attribute) }.freeze
        )
      end

      def slot_entry(attribute)
        cardinality = attribute['cardinality'].is_a?(Hash) ? attribute['cardinality'] : {}
        min = cardinality['min']
        max = cardinality['max']
        min = (attribute['required'] ? '1' : '0') if min.nil?
        max = (attribute['collection'] ? '*' : '1') if max.nil?
        min = min.to_s
        max = max.to_s
        max = '*' if %w[n N unbounded].include?(max)
        Vocabulary::SlotEntry.new(
          name: attribute['name'].to_s.freeze,
          type: attribute['type']&.to_s&.freeze,
          min: min.freeze,
          max: max.freeze,
          values: Array(attribute['values']).map { |value| value.to_s.freeze }.freeze,
          default: freeze_value(attribute['default']),
          pattern: attribute['pattern']&.to_s&.freeze
        )
      end

      def freeze_value(value)
        case value
        when String then value.dup.freeze
        when Array then value.map { |item| freeze_value(item) }.freeze
        when Hash then value.transform_values { |item| freeze_value(item) }.freeze
        else value
        end
      end
    end
  end
end
