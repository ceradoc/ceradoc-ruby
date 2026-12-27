# frozen_string_literal: true

require 'spec_helper'
require 'json'

# ceradoc/ceradoc-ruby#703: a definition-list source line is scanned for the
# FIRST `::` only (AsciiDoctor's `^(.*?)(::|:;;:)(?:\s|$)`), and everything
# after it is that item's definition — the rest of the line is never
# re-scanned for terms. The grammar took `1*dlist_term` per item, which
# promoted definition text into a second term and cut a code span in half.
RSpec.describe 'Definition-list term scan (#703)' do
  let(:visitor) { Ceradoc::AsciiDoc::Transform::TextExtractVisitor.new }

  def definition_items(text)
    list = Ceradoc::AsciiDoc.parse(text).sections.first
    expect(list).to be_a(Ceradoc::AsciiDoc::Model::List::Definition)
    list.items
  end

  def definition_text(item)
    visitor.extract(item.contents).to_s
  end

  def monospace_texts(item)
    item.contents
        .flat_map(&:content)
        .grep(Ceradoc::AsciiDoc::Model::Inline::Monospace)
        .map { |node| visitor.extract(node).to_s }
  end

  describe 'a :: inside the definition text' do
    it 'stays in the definition and is not a second term' do
      items = definition_items("foo:: bar:: baz\n")

      expect(items.size).to eq(1)
      expect(items.first.terms).to eq(['foo'])
      expect(definition_text(items.first)).to eq('bar:: baz')
    end

    it 'yields one DefinitionItem with the whole definition in CoreModel' do
      core = Ceradoc::AsciiDoc.parse_to_core("foo:: bar:: baz\n")

      item = core.children.first.items.first
      expect(item).to be_a(Ceradoc::CoreModel::DefinitionItem)
      expect(item.terms).to eq(['foo'])
      expect(item.definitions).to eq(['bar:: baz'])
    end

    it 'keeps the next term line starting a new item' do
      items = definition_items("foo:: bar:: baz\nqux:: quux\n")

      expect(items.map(&:terms)).to eq([['foo'], ['qux']])
      expect(items.map { |item| definition_text(item) }).to eq(['bar:: baz', 'quux'])
    end
  end

  describe 'a :: inside a code span in the definition' do
    let(:source) { "`\"definition\"`:: Definition list (`term:: definition`)\n" }

    it 'parses to one term with the code span whole in the definition' do
      items = definition_items(source)

      expect(items.size).to eq(1)
      expect(items.first.terms).to eq(['`"definition"`'])
      expect(definition_text(items.first)).to eq('Definition list (term:: definition)')
      expect(monospace_texts(items.first)).to eq(['term:: definition'])
    end

    it 'yields the unsplit definition in CoreModel' do
      core = Ceradoc::AsciiDoc.parse_to_core(source)

      item = core.children.first.items.first
      expect(item.terms).to eq(['”definition“'])
      expect(item.definitions).to eq(['Definition list (term:: definition)'])
    end

    it 'renders the definition to Markdown with the code span whole' do
      md = Ceradoc.convert(source, from: :asciidoc, to: :markdown)

      expect(md).to include('Definition list (`term:: definition`)')
    end
  end

  # AsciiDoctor does not make code spans opaque to the term scan:
  # `` `a:: b`:: c `` is dt `` `a `` / dd `` b`:: c ``. The fix must be the
  # plain first-delimiter scan, not a code-span-aware term.
  describe 'a code span the AsciiDoctor term scan splits' do
    it 'splits at the first :: exactly as AsciiDoctor does' do
      items = definition_items("`a:: b`:: c\n")

      expect(items.size).to eq(1)
      expect(items.first.terms).to eq(['`a'])
      expect(definition_text(items.first)).to eq('b`:: c')
    end
  end

  describe 'terms sharing one definition' do
    it 'keeps the consecutive term-line form as one multi-term item' do
      items = definition_items("term1::\nterm2::\nshared definition\n")

      expect(items.size).to eq(1)
      expect(items.first.terms).to eq(%w[term1 term2])
      expect(definition_text(items.first)).to eq('shared definition')
    end

    it 'keeps the multi-term CoreModel shape' do
      core = Ceradoc::AsciiDoc.parse_to_core("term1::\nterm2::\nshared definition\n")

      item = core.children.first.items.first
      expect(item.terms).to eq(%w[term1 term2])
      expect(item.definitions).to eq(['shared definition'])
    end
  end

  describe 'the native engine lane' do
    before do
      skip 'ceradoc native extension not built' unless Ceradoc::Native.available?
    end

    def native_parse_to_core(text)
      artifact = File.read(Ceradoc::AsciiDoc::Parser::GrammarBackend::ARTIFACT_PATH)
      engine = Ceradoc::Native::Engine.new(artifact)
      JSON.parse(engine.parse_to_core(text))
    ensure
      engine&.close
    end

    def definition_item_json(text)
      node = native_parse_to_core(text).fetch('children').first
      expect(node.fetch('type')).to eq('DefinitionList')
      node.fetch('items').first
    end

    it 'agrees with the materialized lane on the code-span definition' do
      item = definition_item_json("`\"definition\"`:: Definition list (`term:: definition`)\n")

      expect(item.fetch('terms')).to eq(['”definition“'])
      expect(item.fetch('definitions')).to eq(['Definition list (term:: definition)'])
    end

    it 'agrees with the materialized lane on foo:: bar:: baz' do
      item = definition_item_json("foo:: bar:: baz\n")

      expect(item.fetch('terms')).to eq(['foo'])
      expect(item.fetch('definitions')).to eq(['bar:: baz'])
    end
  end
end
