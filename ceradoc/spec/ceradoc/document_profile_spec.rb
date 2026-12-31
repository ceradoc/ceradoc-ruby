# frozen_string_literal: true

require 'spec_helper'
require 'json'

# Document profiles (ceradoc-ruby#783): the syntax-neutral label a node
# carries for downstream processing (Metanorma), assigned at the Ceradoc
# layer after the parse → CoreModel transform from the syntax-independent
# CoreModel constructs, whatever carrier syntax the document arrived in.
RSpec.describe 'CoreModel document profiles' do
  let(:asciidoc_source) do
    <<~ADOC
      = Rice

      [bibliography]
      == Bibliography

      [NOTE]
      ====
      A note.
      ====

      [example]
      ====
      An example.
      ====

      == Scope

      == Terms and definitions

      == Sampling

      == Annex A (informative) Determination of defects
    ADOC
  end

  let(:markdown_source) do
    <<~MD
      # Bibliography

      ::: note
      A note.
      :::

      ::: example
      An example.
      :::

      # Scope

      # Terms and definitions

      # Sampling

      # Annex A (informative) Determination of defects
    MD
  end

  let(:selagraph_source) do
    <<~SEL
      ~~ Bibliography
      type: iso-standard.section.bibliography

      {
      type: admonition
      kind: note

      A note.
      }

      {
      type: example
      title: An example

      An example.
      }

      ~~ Scope
      type: iso-standard.section.scope

      ~~ Terms and definitions
      type: iso-standard.section.terms

      ~~ Sampling
      type: iso-standard.section.clause

      ~~ Annex A (informative) Determination of defects
      type: iso-standard.section.annex
    SEL
  end

  def walk(node, out = [])
    return out if node.nil?
    return node.each { |child| walk(child, out) } && out if node.is_a?(Array)
    return out unless node.is_a?(Ceradoc::CoreModel::Base)

    out << node
    node.class.attributes.each_key do |name|
      next if name == :document_profile

      value = node.public_send(name)
      walk(value, out) if value.is_a?(Array) || value.is_a?(Ceradoc::CoreModel::Base)
    end
    out
  end

  def section_labels(core)
    walk(core).grep(Ceradoc::CoreModel::SectionElement)
              .to_h { |section| [section.title, section.document_profile] }
  end

  def labels(core)
    walk(core).filter_map(&:document_profile).tally
  end

  def parse_asciidoc
    Ceradoc.parse(asciidoc_source, format: :asciidoc)
  end

  def parse_markdown
    Ceradoc.parse(markdown_source, format: :markdown)
  end

  def parse_selagraph
    Ceradoc.parse(selagraph_source, format: :selagraph)
  end

  shared_examples 'a profiled document' do
    it 'labels the sections, the note and the example' do
      core = parse_document

      expect(section_labels(core)).to include(
        'Bibliography' => 'bibliography',
        'Scope' => 'scope',
        'Terms and definitions' => 'terms',
        'Sampling' => 'clause',
        'Annex A (informative) Determination of defects' => 'annex'
      )
      expect(labels(core)).to include('note' => 1, 'example' => 1)
    end

    it 'carries the labels on the CoreModel JSON and YAML projections' do
      core = parse_document
      json = JSON.parse(core.to_json)
      nodes = []
      collect = lambda do |value|
        case value
        when Hash
          nodes << value if value.key?('document_profile')
          value.each_value { |child| collect.call(child) }
        when Array then value.each { |child| collect.call(child) }
        end
      end
      collect.call(json)
      expect(nodes.map { |node| node['document_profile'] }).to include(
        'bibliography', 'scope', 'terms', 'clause', 'annex', 'note', 'example'
      )
      expect(core.to_yaml).to include('document_profile: bibliography')
    end

    it 'carries the labels on the Mirror projection' do
      core = parse_document
      mirror = JSON.parse(Ceradoc::Mirror.to_json(core))
      profiles = []
      collect = lambda do |value|
        case value
        when Hash
          profiles << value['attrs']['document_profile'] if value.dig('attrs', 'document_profile')
          value.each_value { |child| collect.call(child) }
        when Array then value.each { |child| collect.call(child) }
        end
      end
      collect.call(mirror)
      expect(profiles).to include('bibliography', 'scope', 'terms', 'clause', 'annex',
                                  'note', 'example')
    end

    it 'keeps the labels through the Mirror round trip' do
      core = parse_document
      transformer = Ceradoc::Mirror::Transformer.new
      restored = transformer.to_core_model(transformer.from_core_model(core))

      expect(labels(restored)).to eq(labels(core))
    end
  end

  describe 'AsciiDoc' do
    let(:parse_document) { parse_asciidoc }

    it_behaves_like 'a profiled document'

    it 'labels a Bibliography heading even without the style' do
      string = "= T\n\n== Bibliography\n\n== Scope\n\n== Terms and definitions\n"
      core = Ceradoc.parse(string, format: :asciidoc)
      expect(section_labels(core)).to eq(
        'Bibliography' => 'bibliography',
        'Scope' => 'scope',
        'Terms and definitions' => 'terms'
      )
    end

    it 'labels the appendix style as annex' do
      string = "= T\n\n[appendix]\n== Sampling procedure\n"
      core = Ceradoc.parse(string, format: :asciidoc)
      expect(section_labels(core)).to eq('Sampling procedure' => 'annex')
    end

    it 'keeps the labels through CoreModel -> AsciiDoc -> CoreModel' do
      core = parse_asciidoc
      rebuilt = Ceradoc.parse(Ceradoc.serialize(core, to: :asciidoc), format: :asciidoc)

      expect(section_labels(rebuilt)).to eq(section_labels(core))
      expect(labels(rebuilt)).to eq(labels(core))
    end
  end

  describe 'Markdown' do
    let(:parse_document) { parse_markdown }

    it_behaves_like 'a profiled document'

    it 'labels a conventional heading' do
      core = Ceradoc.parse("# Bibliography\n\n# Scope\n\n# Sampling\n", format: :markdown)
      expect(section_labels(core)).to eq(
        'Bibliography' => 'bibliography',
        'Scope' => 'scope',
        'Sampling' => 'clause'
      )
    end

    it 'keeps the labels through CoreModel -> Markdown -> CoreModel' do
      core = parse_markdown
      rebuilt = Ceradoc.parse(Ceradoc.serialize(core, to: :markdown), format: :markdown)

      expect(section_labels(rebuilt)).to eq(section_labels(core))
      expect(labels(rebuilt)).to eq(labels(core))
    end
  end

  describe 'Selagraph' do
    let(:parse_document) { parse_selagraph }

    it_behaves_like 'a profiled document'

    it 'labels a typed section by its declared type' do
      core = Ceradoc.parse(
        "~~ Scope\ntype: iso-standard.section.scope\n\n~~ Definitions\ntype: iso-standard.section.terms_and_defs\n",
        format: :selagraph
      )
      expect(section_labels(core)).to eq(
        'Scope' => 'scope', 'Definitions' => 'terms'
      )
    end

    it 'keeps the labels through CoreModel -> Selagraph -> CoreModel' do
      core = parse_selagraph
      rebuilt = Ceradoc.parse(Ceradoc.serialize(core, to: :selagraph), format: :selagraph)

      expect(section_labels(rebuilt)).to eq(section_labels(core))
      expect(labels(rebuilt)).to eq(labels(core))
    end
  end

  it 'assigns the same label to the same construct from every syntax' do
    asciidoc = labels(parse_asciidoc)
    markdown = labels(parse_markdown)
    selagraph = labels(parse_selagraph)

    expect(asciidoc).to eq(markdown)
    expect(asciidoc).to eq(selagraph)
  end
end
