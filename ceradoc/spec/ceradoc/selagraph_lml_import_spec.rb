# frozen_string_literal: true

require 'spec_helper'
require 'json'

# Selagraph LML model-schema import (ceradoc-ruby#635; edition 4, Model
# schema import): `use <module> from "<path>"` names an LML model schema
# resolved by the engine — `Ceradoc::Native.lml_import`, lutaml-rs's LML
# runtime, no LML reader in this lane — and exposes its classes as the
# module's semantic types, with their attributes as slots. The same
# resolved vocabulary table feeds `types.available` and `model.describe`.
RSpec.describe 'Selagraph LML model-schema import' do
  fixtures_dir = File.expand_path('../fixtures/selagraph', __dir__)
  ceramics_path = File.join(fixtures_dir, 'ceramics.lml')

  describe 'the `use ... from` import form' do
    let(:source) { "use ceramics from \"models/ceramics.lml\"\n" }

    it 'parses the module name and the schema path' do
      import = Ceradoc::Selagraph.parse(source).blocks.first

      expect(import).to be_a(Ceradoc::Selagraph::Model::ModuleImport)
      expect(import.name).to eq('ceramics')
      expect(import.from).to eq('models/ceramics.lml')
    end

    it 'parses a bare `use` with no schema path' do
      import = Ceradoc::Selagraph.parse("use iso-standard\n").blocks.first

      expect(import.name).to eq('iso-standard')
      expect(import.from).to be_nil
    end

    it 'round-trips through the serializer' do
      out = Ceradoc::Selagraph::Serializer.serialize(Ceradoc::Selagraph.parse(source))

      expect(out).to eq(source)
    end

    it 'round-trips through CoreModel' do
      core = Ceradoc::Selagraph.parse_to_core(source)
      rebuilt = Ceradoc.serialize(core, to: :selagraph)

      expect(rebuilt).to include('use ceramics from "models/ceramics.lml"')
      reparsed = Ceradoc::Selagraph.parse(rebuilt).blocks.first
      expect(reparsed.from).to eq('models/ceramics.lml')
    end
  end

  describe 'translating the schema into the module vocabulary' do
    before do
      skip 'native extension unavailable' unless Ceradoc::Native.available?
    end

    let(:schema) do
      table = Ceradoc::Native.lml_import(File.read(ceramics_path))
      Ceradoc::Selagraph::ImportedSchema.from_table(
        module_name: 'ceramics', path: 'ceramics.lml', table_json: table
      )
    end

    it 'qualifies the classes by the module name, kind segment hyphenated' do
      expect(schema.types.map(&:qualified_name)).to eq(['ceramics.ceramic'])
      expect(schema.model_name).to eq('Ceramics')
      expect(schema.model_version).to eq('1.0.0')
      expect(Ceradoc::Selagraph::ImportedSchema.kind_segment('IsoIdentifier'))
        .to eq('iso-identifier')
    end

    it 'reads class attributes as slots with their cardinality and values' do
      type = schema.types.first

      expect(type.slots.map(&:name)).to eq(%w[location kiln style notes])
      location = type.slots.find { |slot| slot.name == 'location' }
      expect(location.type).to eq('String')
      expect(location.required?).to be(true)
      expect(location.min).to eq('1')
      expect(location.max).to eq('1')
      style = type.slots.find { |slot| slot.name == 'style' }
      expect(style.values).to eq(%w[raku stoneware])
      notes = type.slots.find { |slot| slot.name == 'notes' }
      expect(notes.collection?).to be(true)
      expect(notes.min).to eq('0')
      expect(notes.max).to eq('2')
    end
  end

  describe 'evaluating a document that imports an LML schema' do
    before do
      skip 'native extension unavailable' unless Ceradoc::Native.available?
    end

    let(:document) do
      <<~SEL
        mode: interpretive

        use ceramics from "ceramics.lml"

        ~~ Scope
        type: ceramics.ceramic
        location: Kyoto
        kiln: Noborigama
        style: raku

        Types are { types.available } and modules { modules.loaded }.

        The description is { model.describe("ceramics.ceramic") }.
      SEL
    end

    let(:result) do
      Ceradoc::Selagraph.evaluate(document, options: { base_dir: fixtures_dir })
    end

    it 'resolves the imported class as a module type without diagnostics' do
      expect(result.diagnostics).to be_empty
      expect(result.vocabulary.type?('ceramics.ceramic')).to be(true)
      expect(result.vocabulary.module?('ceramics')).to be(true)
    end

    it 'reports the imported type and its slots through introspection' do
      out = Ceradoc::Selagraph::Serializer.serialize(result.document)

      expect(out).to include('Types are ceramics.ceramic and modules ceramics.')
      expect(out).to include(
        'The description is type ceramics.ceramic; slots: location: String[1..1]; ' \
        'kiln: String[0..1]; style: String[0..1] values: raku, stoneware; ' \
        'notes: String[0..2].'
      )
    end

    it 'qualifies the types by the module name written in the use' do
      text = "mode: interpretive\n\nuse pots from \"ceramics.lml\"\n\nBody.\n"
      renamed = Ceradoc::Selagraph.evaluate(text, options: { base_dir: fixtures_dir })

      expect(renamed.vocabulary.type?('pots.ceramic')).to be(true)
      expect(renamed.vocabulary.type?('ceramics.ceramic')).to be(false)
    end

    it 'reports a path that cannot be read, naming the module and the path' do
      text = "mode: interpretive\n\nuse ceramics from \"missing.lml\"\n\nBody.\n"
      missing = Ceradoc::Selagraph.evaluate(text, options: { base_dir: fixtures_dir })

      diagnostic = missing.diagnostics.find { |entry| entry.code == :import_failed }
      expect(diagnostic).not_to be_nil
      expect(diagnostic.message).to include('ceramics')
      expect(diagnostic.message).to include('missing.lml')
      expect(missing.diagnostics.map(&:code)).not_to include(:unknown_module)
    end

    it 'reports a document that is not an LML model' do
      text = "mode: interpretive\n\nuse ceramics from \"sample.sel\"\n\nBody.\n"
      invalid = Ceradoc::Selagraph.evaluate(text, options: { base_dir: fixtures_dir })

      expect(invalid.diagnostics.map(&:code)).to include(:import_failed)
    end

    it 'reports a second import of one module name and keeps the first' do
      text = "mode: interpretive\n\nuse ceramics from \"ceramics.lml\"\n" \
             "use ceramics from \"other.lml\"\n\nBody.\n"
      duplicate = Ceradoc::Selagraph.evaluate(text, options: { base_dir: fixtures_dir })

      expect(duplicate.diagnostics.map(&:code)).to include(:duplicate_import)
      expect(duplicate.vocabulary.type?('ceramics.ceramic')).to be(true)
    end
  end

  describe 'LML document fill-in inside evaluation' do
    before do
      skip 'native extension unavailable' unless Ceradoc::Native.available?
    end

    def evaluate(source, **options)
      base = File.expand_path('../fixtures/selagraph', __dir__)
      Ceradoc::Selagraph.evaluate(source, options: { base_dir: base, **options })
    end

    let(:filled_document) do
      <<~SEL
        mode: interpretive

        use ceramics from "ceramics.lml"

        ~~ Scope
        type: ceramics.ceramic
        location: Kyoto
        kiln: Noborigama
        style: raku

        Types are { types.available }.
      SEL
    end

    it 'fills a typed section into an instance of the imported class and materializes it' do
      result = evaluate(filled_document)

      expect(result.diagnostics).to be_empty
      expect(result.materializations.size).to eq(1)
      instance = result.materializations.first
      expect(instance).to be_a(Ceradoc::Selagraph::Materialization)
      expect(instance.type_name).to eq('ceramics.ceramic')
      expect(instance.class_name).to eq('Ceramic')
      expect(instance.format).to eq('json')
      expect(instance.path).to eq('document.Scope')
      expect(instance.instance).to eq(
        'location' => 'Kyoto', 'kiln' => 'Noborigama', 'style' => 'raku'
      )
      expect(JSON.parse(instance.text)).to eq(instance.instance)
      expect(result.instances).to eq(result.materializations)
    end

    it 'materializes through the model mappings in the requested wire format' do
      result = evaluate(filled_document, materialize_format: 'xml')

      expect(result.diagnostics).to be_empty
      text = result.materializations.first.text
      expect(text).to start_with('<ceramic xmlns="http://example.com/ceramics">')
      expect(text).to include('<location>Kyoto</location>')
      expect(text).to include('<style>raku</style>')
    end

    it 'reports a missing required slot as a schema violation and fills nothing' do
      source = <<~SEL
        mode: interpretive

        use ceramics from "ceramics.lml"

        ~~ Scope
        type: ceramics.ceramic
        kiln: Noborigama
        style: raku
      SEL
      result = evaluate(source)

      expect(result.materializations).to be_empty
      diagnostic = result.diagnostics.find { |entry| entry.code == :schema_violation }
      expect(diagnostic).not_to be_nil
      expect(diagnostic.message).to include('location')
    end

    it 'reports a value outside the permitted set as a schema violation' do
      source = <<~SEL
        mode: interpretive

        use ceramics from "ceramics.lml"

        ~~ Scope
        type: ceramics.ceramic
        location: Kyoto
        style: wood-fired
      SEL
      result = evaluate(source)

      expect(result.materializations).to be_empty
      expect(result.diagnostics.map(&:code)).to include(:schema_violation)
    end

    it 'fills a typed block whose type names an imported class' do
      source = <<~SEL
        mode: interpretive

        use ceramics from "ceramics.lml"

        {
        type: ceramics.ceramic
        location: Kyoto
        kiln: Noborigama
        style: raku
        }
      SEL
      result = evaluate(source)

      expect(result.diagnostics).to be_empty
      expect(result.materializations.size).to eq(1)
      expect(result.materializations.first.type_name).to eq('ceramics.ceramic')
      expect(result.materializations.first.instance)
        .to eq('location' => 'Kyoto', 'kiln' => 'Noborigama', 'style' => 'raku')
    end

    it 'collects a repeated slot into its collection' do
      source = <<~SEL
        mode: interpretive

        use ceramics from "ceramics.lml"

        ~~ Scope
        type: ceramics.ceramic
        location: Kyoto
        notes: first note
        notes: second note
      SEL
      result = evaluate(source)

      expect(result.diagnostics).to be_empty
      expect(result.materializations.first.instance['notes'])
        .to eq(['first note', 'second note'])
    end
  end

  describe 'the native engine LML entry points' do
    before do
      skip 'native extension unavailable' unless Ceradoc::Native.available?
    end

    let(:engine) do
      artifact = File.read(File.expand_path('../../grammar/ceradoc-selagraph.artifact.json', __dir__))
      Ceradoc::Native::Engine.new(artifact)
    end

    after { engine.close }

    it 'imports, describes, fills, materializes, validates and schemas a model' do
      import = engine.lml_import(File.read(ceramics_path))
      table = JSON.parse(import)
      expect(table['format']).to eq('ceradoc.lml.vocabulary/1')
      expect(table['classes'].map { |klass| klass['name'] }).to eq(['Ceramic'])

      described = JSON.parse(engine.lml_describe(import, 'Ceramic'))
      expect(described['attributes'].map { |attribute| attribute['name'] })
        .to eq(%w[location kiln style notes])

      data = '{"location":"Kyoto","kiln":"Noborigama","style":"raku"}'
      filled = JSON.parse(engine.lml_fill(import, 'Ceramic', data))
      expect(filled).to eq(
        'location' => 'Kyoto', 'kiln' => 'Noborigama', 'style' => 'raku'
      )

      xml = engine.lml_materialize(import, 'Ceramic', data, 'xml')
      expect(xml).to start_with('<ceramic xmlns="http://example.com/ceramics">')
      expect(xml).to include('<location>Kyoto</location>')

      expect(JSON.parse(engine.lml_validate(import, 'Ceramic', data))).to eq([])
      diagnostics = JSON.parse(engine.lml_validate(import, 'Ceramic', '{"kiln":"x"}'))
      expect(diagnostics.first['code']).to eq('required_attribute')

      schema = JSON.parse(engine.lml_schema_json(import, ''))
      expect(schema['$schema']).to include('json-schema.org')
    end
  end
end
