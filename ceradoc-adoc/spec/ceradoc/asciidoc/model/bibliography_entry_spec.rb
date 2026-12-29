# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ceradoc::AsciiDoc::Model::BibliographyEntry do
  describe '.coerce_ref_text' do
    it 'returns empty string for nil' do
      expect(described_class.coerce_ref_text(nil)).to eq('')
    end

    it 'returns a plain string unchanged' do
      expect(described_class.coerce_ref_text('Smith 2023')).to eq('Smith 2023')
    end

    it 'concatenates an Array of strings' do
      expect(described_class.coerce_ref_text(%w[Smith 2023])).to eq('Smith2023')
    end

    it 'stringifies non-String scalars' do
      expect(described_class.coerce_ref_text(42)).to eq('42')
    end

    it 'recurses through nested arrays' do
      expect(described_class.coerce_ref_text(['a', %w[b c]])).to eq('abc')
    end
  end

  describe '.new' do
    it 'builds an entry with all fields' do
      entry = described_class.new(
        anchor_name: 'smith2023',
        document_id: 'ISO-1234',
        ref_text: 'Smith (2023)',
        line_break: "\n"
      )
      expect(entry.anchor_name).to eq('smith2023')
      expect(entry.document_id).to eq('ISO-1234')
      expect(entry.ref_text).to eq('Smith (2023)')
      expect(entry.line_break).to eq("\n")
    end

    it 'defaults line_break to empty string' do
      expect(described_class.new.line_break).to eq('')
    end

    it 'defaults the inline content runs to an empty collection' do
      expect(described_class.new.content).to eq([])
    end

    it 'keeps typed inline content runs and serializes their markup' do
      italic = Ceradoc::AsciiDoc::Model::Inline::Italic.new(content: 'Title', unconstrained: false)
      entry = described_class.new(anchor_name: 'smith2023', ref_text: 'Title', content: [italic])

      expect(entry.content.map(&:class)).to eq([Ceradoc::AsciiDoc::Model::Inline::Italic])
      expect(entry.to_adoc).to eq('* [[[smith2023]]], _Title_')
    end
  end
end
