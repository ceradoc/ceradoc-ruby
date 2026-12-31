# frozen_string_literal: true

require 'spec_helper'
require 'json'

RSpec.describe Ceradoc::Mirror::MirrorJsonFormat do
  let(:document) do
    Ceradoc::CoreModel::DocumentElement.new(
      title: 'Test',
      children: [
        Ceradoc::CoreModel::ParagraphBlock.new(content: 'Hello')
      ]
    )
  end

  describe '.serialize' do
    it 'serializes a CoreModel document to Mirror JSON' do
      json = described_class.serialize(document)
      parsed = JSON.parse(json)

      expect(parsed['type']).to eq('doc')
      expect(parsed['attrs']['title']).to eq('Test')
      expect(parsed['content'].first['type']).to eq('paragraph')
    end
  end

  describe '.parse_to_core' do
    it 'parses Mirror JSON back to CoreModel' do
      json = described_class.serialize(document)
      core = described_class.parse_to_core(json)

      expect(core).to be_a(Ceradoc::CoreModel::DocumentElement)
      expect(core.title).to eq('Test')
      expect(core.children.first.content).to eq('Hello')
    end

    it 'raises ParseError for invalid Mirror JSON' do
      expect do
        described_class.parse_to_core('not json')
      end.to raise_error(Ceradoc::Mirror::ParseError)
    end
  end

  describe '.parse' do
    it 'returns a Mirror document node' do
      json = described_class.serialize(document)

      expect(described_class.parse(json)).to be_a(Ceradoc::Mirror::Node::Document)
    end
  end

  describe '.to_core' do
    it 'transforms a Mirror node tree to CoreModel' do
      node = Ceradoc::Mirror.from_json(described_class.serialize(document))

      expect(described_class.to_core(node).title).to eq('Test')
    end
  end

  describe '.serialize?' do
    it 'returns true' do
      expect(described_class.serialize?).to be true
    end
  end

  describe '.handles_model?' do
    it 'returns false for non-Mirror objects' do
      expect(described_class.handles_model?(Object.new)).to be false
    end

    it 'returns true for Mirror nodes' do
      node = Ceradoc::Mirror.transform(document)

      expect(described_class.handles_model?(node)).to be true
    end
  end
end
