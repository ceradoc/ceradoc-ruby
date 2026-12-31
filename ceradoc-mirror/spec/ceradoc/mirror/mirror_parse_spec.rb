# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'tmpdir'
require 'date'

RSpec.describe Ceradoc::Mirror::Parser do
  def parse_error(text, format:)
    Ceradoc.parse(text, format: format)
  rescue Ceradoc::Mirror::ParseError => e
    e
  end

  let(:document) do
    Ceradoc::CoreModel::DocumentElement.new(
      title: 'Round Trip',
      children: [
        Ceradoc::CoreModel::ParagraphBlock.new(content: 'Hello world'),
        Ceradoc::CoreModel::SectionElement.new(
          title: 'Section One', level: 1, id: 'section-one',
          children: [
            Ceradoc::CoreModel::AnnotationBlock.new(
              annotation_type: 'note', content: 'heads up'
            ),
            Ceradoc::CoreModel::SourceBlock.new(
              content: "puts 'hi'", language: 'ruby'
            )
          ]
        )
      ]
    )
  end

  describe '.parse' do
    it 'decodes Mirror JSON into the typed node tree' do
      json = Ceradoc.serialize(document, to: :mirror_json)
      node = described_class.new(format: :mirror_json).parse(json)

      expect(node).to be_a(Ceradoc::Mirror::Node::Document)
      expect(node.attrs.title).to eq('Round Trip')
    end

    it 'decodes Mirror YAML into the typed node tree' do
      yaml = Ceradoc.serialize(document, to: :mirror_yaml)
      node = described_class.new(format: :mirror_yaml).parse(yaml)

      expect(node).to be_a(Ceradoc::Mirror::Node::Document)
      expect(node.attrs.title).to eq('Round Trip')
    end
  end

  describe '.parse_to_core' do
    it 'reads Mirror JSON back into CoreModel' do
      json = Ceradoc.serialize(document, to: :mirror_json)
      core = described_class.new(format: :mirror_json).parse_to_core(json)

      expect(core).to be_a(Ceradoc::CoreModel::DocumentElement)
      expect(core.title).to eq('Round Trip')
      expect(core.children.first).to be_a(Ceradoc::CoreModel::ParagraphBlock)
      expect(core.children.first.content).to eq('Hello world')
      section = core.children.last
      expect(section).to be_a(Ceradoc::CoreModel::SectionElement)
      expect(section.title).to eq('Section One')
      expect(section.level).to eq(1)
      expect(section.children.map(&:class)).to include(
        Ceradoc::CoreModel::AnnotationBlock,
        Ceradoc::CoreModel::SourceBlock
      )
    end

    it 'reads Mirror YAML back into CoreModel' do
      yaml = Ceradoc.serialize(document, to: :mirror_yaml)
      core = described_class.new(format: :mirror_yaml).parse_to_core(yaml)

      expect(core).to be_a(Ceradoc::CoreModel::DocumentElement)
      expect(core.title).to eq('Round Trip')
      expect(core.children.first.content).to eq('Hello world')
    end

    it 'reads Mirror YAML frontmatter dates back into CoreModel' do
      dated = Ceradoc::CoreModel::DocumentElement.new(
        children: [
          Ceradoc::CoreModel::FrontmatterBlock.new(
            entries: Ceradoc::CoreModel::FrontmatterBlock::Codec
              .entries_from_hash('when' => Date.new(2026, 12, 31))
          ),
          Ceradoc::CoreModel::ParagraphBlock.new(content: 'Body')
        ]
      )
      yaml = Ceradoc.serialize(dated, to: :mirror_yaml)
      core = described_class.new(format: :mirror_yaml).parse_to_core(yaml)
      frontmatter = core.children.find do |child|
        child.is_a?(Ceradoc::CoreModel::FrontmatterBlock)
      end

      expect(frontmatter).not_to be_nil
      expect(frontmatter.entry('when')).to eq(Date.new(2026, 12, 31))
    end

    it 'reads the JS-shape partitioned document back into CoreModel' do
      partitioned = Ceradoc::Mirror.transform(document, partition_structural: true)
      json = JSON.generate(partitioned.to_hash)
      core = described_class.new(format: :mirror_json).parse_to_core(json)

      sections = core.children.select do |child|
        child.is_a?(Ceradoc::CoreModel::SectionElement)
      end
      expect(sections.map(&:title)).to eq(['Section One'])
    end

    it 'preserves a semantic round-trip through Mirror JSON' do
      json = Ceradoc.serialize(document, to: :mirror_json)
      rebuilt = described_class.new(format: :mirror_json).parse_to_core(json)
      rerendered = Ceradoc.serialize(rebuilt, to: :mirror_json)

      expect(JSON.parse(rerendered)).to eq(JSON.parse(json))
    end

    it 'accepts format aliases json and yaml' do
      json = Ceradoc.serialize(document, to: :mirror_json)
      yaml = Ceradoc.serialize(document, to: :mirror_yaml)

      expect(described_class.new(format: :json).parse_to_core(json).title)
        .to eq('Round Trip')
      expect(described_class.new(format: :yaml).parse_to_core(yaml).title)
        .to eq('Round Trip')
    end

    it 'rejects an unsupported format' do
      expect do
        described_class.new(format: :asciidoc)
      end.to raise_error(Ceradoc::UnsupportedFormatError, /asciidoc/)
    end
  end

  describe 'format registration' do
    it 'parses Mirror JSON through Ceradoc.parse' do
      json = Ceradoc.serialize(document, to: :mirror_json)
      core = Ceradoc.parse(json, format: :mirror_json)

      expect(core.title).to eq('Round Trip')
      expect(Ceradoc.format_capabilities[:mirror_json])
        .to include(parse: true, serialize: true)
    end

    it 'parses Mirror YAML through Ceradoc.parse' do
      yaml = Ceradoc.serialize(document, to: :mirror_yaml)
      core = Ceradoc.parse(yaml, format: :mirror_yaml)

      expect(core.title).to eq('Round Trip')
      expect(Ceradoc.format_capabilities[:mirror_yaml])
        .to include(parse: true, serialize: true)
    end

    it 'converts Mirror JSON to Mirror YAML through CoreModel' do
      json = Ceradoc.serialize(document, to: :mirror_json)
      yaml = Ceradoc.convert(json, from: :mirror_json, to: :mirror_yaml)
      core = Ceradoc.parse(yaml, format: :mirror_yaml)

      expect(core.title).to eq('Round Trip')
      expect(core.children.first.content).to eq('Hello world')
    end

    it 'parses a .mirror.json file via parse_file' do
      Dir.mktmpdir do |dir|
        path = File.join(dir, 'doc.mirror.json')
        File.write(path, Ceradoc.serialize(document, to: :mirror_json))

        core = Ceradoc.parse_file(path)

        expect(core.title).to eq('Round Trip')
      end
    end

    it 'parses a .mirror.yaml file via parse_file' do
      Dir.mktmpdir do |dir|
        path = File.join(dir, 'doc.mirror.yaml')
        File.write(path, Ceradoc.serialize(document, to: :mirror_yaml))

        core = Ceradoc.parse_file(path)

        expect(core.title).to eq('Round Trip')
      end
    end

    it 'exposes Mirror node trees as a format model handled by the mirror formats' do
      node = Ceradoc::Mirror.transform(document)

      expect(Ceradoc::Mirror::MirrorJsonFormat.handles_model?(node)).to be(true)
      expect(Ceradoc::Mirror::MirrorYamlFormat.handles_model?(node)).to be(true)
      expect(Ceradoc.to_core(node)).to be_a(Ceradoc::CoreModel::DocumentElement)
    end
  end

  describe 'invalid input' do
    it 'raises a positioned ParseError for malformed JSON' do
      error = parse_error("{\"type\": \"doc\",\n \"content\": [\n", format: :mirror_json)

      expect(error).to be_a(Ceradoc::Mirror::ParseError)
      expect(error).to be_a(Ceradoc::ParseError)
      expect(error.source).to include('"type"')
      expect(error.line).to eq(3)
      expect(error.format).to eq(:mirror_json)
    end

    it 'raises a positioned ParseError for malformed YAML' do
      error = parse_error("type: doc\ncontent:\n  - type: paragraph\n    content: [\n",
                          format: :mirror_yaml)

      expect(error).to be_a(Ceradoc::Mirror::ParseError)
      expect(error).to be_a(Ceradoc::ParseError)
      expect(error.line).to eq(5)
      expect(error.column).to be_a(Integer)
      expect(error.format).to eq(:mirror_yaml)
    end

    it 'raises a positioned ParseError for an unknown node type' do
      json = JSON.pretty_generate(
        'type' => 'doc',
        'content' => [{ 'type' => 'mystery_node' }]
      )
      error = parse_error(json, format: :mirror_json)

      expect(error).to be_a(Ceradoc::Mirror::ParseError)
      expect(error.message).to match(/Unknown mirror node type/)
      expect(error.line).to eq(5)
      expect(error.column).to eq(16)
    end

    it 'raises a positioned ParseError for an unknown nested node type in YAML' do
      error = parse_error("type: doc\ncontent:\n  - type: mystery_node\n",
                          format: :mirror_yaml)

      expect(error).to be_a(Ceradoc::Mirror::ParseError)
      expect(error.message).to include('mystery_node')
      expect(error.line).to eq(3)
    end

    it 'rejects a root node that is not a document' do
      json = JSON.generate('type' => 'paragraph',
                           'content' => [{ 'type' => 'text', 'text' => 'x' }])
      error = parse_error(json, format: :mirror_json)

      expect(error).to be_a(Ceradoc::Mirror::ParseError)
      expect(error.message).to match(/root must have type 'doc'/)
    end

    it 'rejects a non-object JSON document' do
      error = parse_error('[]', format: :mirror_json)

      expect(error).to be_a(Ceradoc::Mirror::ParseError)
      expect(error.message).to match(/must be a JSON object or YAML mapping/)
    end

    it 'rejects an empty input' do
      error = parse_error('', format: :mirror_yaml)

      expect(error).to be_a(Ceradoc::Mirror::ParseError)
      expect(error.message).to match(/must be a JSON object or YAML mapping/)
    end

    it 'wraps malformed node structures as a ParseError' do
      error = parse_error('{"type":"doc","content":"not-an-array"}',
                          format: :mirror_json)

      expect(error).to be_a(Ceradoc::Mirror::ParseError)
    end
  end
end

RSpec.describe Ceradoc::Mirror do
  let(:document) do
    Ceradoc::CoreModel::DocumentElement.new(
      title: 'API',
      children: [Ceradoc::CoreModel::ParagraphBlock.new(content: 'Body')]
    )
  end

  describe '.from_json' do
    it 'returns a Mirror document node' do
      json = Ceradoc.serialize(document, to: :mirror_json)

      expect(described_class.from_json(json)).to be_a(Ceradoc::Mirror::Node::Document)
    end
  end

  describe '.from_yaml' do
    it 'returns a Mirror document node' do
      yaml = Ceradoc.serialize(document, to: :mirror_yaml)

      expect(described_class.from_yaml(yaml)).to be_a(Ceradoc::Mirror::Node::Document)
    end
  end

  describe '.parse' do
    it 'reads Mirror JSON into CoreModel' do
      json = Ceradoc.serialize(document, to: :mirror_json)

      expect(described_class.parse(json)).to be_a(Ceradoc::CoreModel::DocumentElement)
      expect(described_class.parse(json).title).to eq('API')
    end

    it 'reads Mirror YAML into CoreModel' do
      yaml = Ceradoc.serialize(document, to: :mirror_yaml)

      expect(described_class.parse(yaml, format: :mirror_yaml).title).to eq('API')
    end
  end

  describe '.parse_node' do
    it 'returns the typed Mirror node tree' do
      json = Ceradoc.serialize(document, to: :mirror_json)

      expect(described_class.parse_node(json))
        .to be_a(Ceradoc::Mirror::Node::Document)
    end
  end

  describe '.parse_to_core' do
    it 'defaults to Mirror JSON' do
      json = Ceradoc.serialize(document, to: :mirror_json)

      expect(described_class.parse_to_core(json).title).to eq('API')
    end
  end

  describe '.to_core' do
    it 'transforms a Mirror node tree to CoreModel' do
      node = described_class.transform(document)

      expect(described_class.to_core(node).title).to eq('API')
    end
  end
end
