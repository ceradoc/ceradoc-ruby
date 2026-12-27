# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'fileutils'

RSpec.describe Ceradoc::Diff do
  def adoc(text)
    Ceradoc.parse(text, format: :asciidoc)
  end

  def markdown(text)
    Ceradoc.parse(text, format: :markdown)
  end

  def table_doc
    <<~ADOC
      = Doc

      |===
      | Name | Value
      | a | 1
      | b | 2
      |===
    ADOC
  end

  describe '.compare' do
    it 'reports no changes for a document against itself' do
      doc = adoc("= Doc\n\nIntro.\n\n== Section\n\nBody.\n")

      report = described_class.compare(doc, doc)

      expect(report.changed?).to be(false)
      expect(report.changes).to eq([])
    end

    it 'reports no changes after the canonical formatter' do
      text = "= Title\n\n\n\n\npara\n\n== Section\n\nbody\n"
      formatted = Ceradoc::Formatter.format(text, format: :asciidoc)

      report = described_class.compare(adoc(text), adoc(formatted))

      expect(formatted).not_to eq(text)
      expect(report.changed?).to be(false)
    end

    it 'reports a renamed section title as one changed at the section path' do
      report = described_class.compare(adoc("= Doc\n\n== Old Title\n\nBody.\n"),
                                       adoc("= Doc\n\n== New Title\n\nBody.\n"))

      expect(report.changes.length).to eq(1)
      change = report.changes.first
      expect(change.kind).to eq('changed')
      expect(change.changed?).to be(true)
      expect(change.path).to eq('section[1]')
      expect(change.element_class).to eq('SectionElement')
      expect(change.before).to eq('Old Title')
      expect(change.after).to eq('New Title')
      expect(change.to_s).to eq('~ section[1]: "Old Title" → "New Title"')
    end

    it 'reports a changed paragraph as one changed at the paragraph path' do
      report = described_class.compare(adoc("= Doc\n\nIntro one.\n\nSecond.\n"),
                                       adoc("= Doc\n\nIntro two.\n\nSecond.\n"))

      expect(report.changes.length).to eq(1)
      change = report.changes.first
      expect(change.kind).to eq('changed')
      expect(change.path).to eq('paragraph[1]')
      expect(change.element_class).to eq('ParagraphBlock')
      expect(change.before).to eq('Intro one.')
      expect(change.after).to eq('Intro two.')
    end

    it 'reports an added list item at the list item path' do
      report = described_class.compare(adoc("= Doc\n\n* one\n* two\n"),
                                       adoc("= Doc\n\n* one\n* two\n* three\n"))

      expect(report.changes.length).to eq(1)
      change = report.changes.first
      expect(change.kind).to eq('added')
      expect(change.added?).to be(true)
      expect(change.path).to eq('list_block[1]/list_item[3]')
      expect(change.element_class).to eq('ListItem')
      expect(change.before).to be_nil
      expect(change.after).to eq('three')
      expect(change.to_s).to eq('+ list_block[1]/list_item[3] (ListItem) "three"')
    end

    it 'reports a removed table row at the table row path' do
      report = described_class.compare(adoc(table_doc), adoc(table_doc.sub("| b | 2\n", '')))

      expect(report.changes.length).to eq(1)
      change = report.changes.first
      expect(change.kind).to eq('removed')
      expect(change.removed?).to be(true)
      expect(change.path).to eq('table[1]/table_row[3]')
      expect(change.element_class).to eq('TableRow')
      expect(change.before).to eq('b | 2')
      expect(change.after).to be_nil
      expect(change.to_s).to eq('- table[1]/table_row[3] (TableRow) "b | 2"')
    end

    it 'reports a changed table cell at the cell path' do
      report = described_class.compare(adoc(table_doc), adoc(table_doc.sub('| a | 1', '| a | 9')))

      expect(report.changes.length).to eq(1)
      change = report.changes.first
      expect(change.kind).to eq('changed')
      expect(change.path).to eq('table[1]/table_row[2]/table_cell[2]')
      expect(change.before).to eq('1')
      expect(change.after).to eq('9')
    end

    it 'reports a reordered list item as moved' do
      report = described_class.compare(adoc("= Doc\n\n* one\n* two\n"),
                                       adoc("= Doc\n\n* two\n* one\n"))

      expect(report.changes.length).to eq(1)
      change = report.changes.first
      expect(change.kind).to eq('moved')
      expect(change.moved?).to be(true)
      expect(change.path).to eq('list_block[1]/list_item[2]')
      expect(change.from_path).to eq('list_block[1]/list_item[1]')
      expect(change.element_class).to eq('ListItem')
      expect(change.after).to eq('one')
    end

    it 'reports an added section with its own paragraph path' do
      report = described_class.compare(adoc("= Doc\n\n== A\n\nx\n"),
                                       adoc("= Doc\n\n== A\n\nx\n\n== B\n\ny\n"))

      expect(report.changes.map(&:kind)).to eq(['added'])
      expect(report.changes.first.path).to eq('section[2]')
      expect(report.changes.first.element_class).to eq('SectionElement')
    end

    it 'reports an array attribute against nil as changed instead of raising' do
      with_lines = Ceradoc::CoreModel::DocumentElement.new(
        children: [Ceradoc::CoreModel::ParagraphBlock.new(content: 'Body.', lines: ['Body.'])]
      )
      without_lines = Ceradoc::CoreModel::DocumentElement.new(
        children: [Ceradoc::CoreModel::ParagraphBlock.new(content: 'Body.')]
      )

      report = described_class.compare(with_lines, without_lines)

      expect(report.changes.length).to eq(1)
      expect(report.changes.first.kind).to eq('changed')
      expect(report.changes.first.path).to eq('paragraph[1]')
    end

    it 'compares an AsciiDoc document against its Markdown conversion' do
      adoc_text = <<~ADOC
        = Doc

        == Section

        Body paragraph.

        |===
        | A | B
        | 1 | 2
        |===
      ADOC
      md_text = Ceradoc.convert(adoc_text, from: :asciidoc, to: :markdown)

      report = described_class.compare(adoc(adoc_text), markdown(md_text))

      expect(report.changed?).to be(true)
      report.changes.each do |change|
        expect(Ceradoc::Diff::Change::KINDS).to include(change.kind)
        expect(Ceradoc::Diff::Path.parse(change.path)).not_to be_nil
      end
      # The AsciiDoc document header has no Markdown counterpart: the
      # conversion downgrades it to a level-1 section, and the diff reports
      # the header as removed instead of hiding the downgrade.
      expect(report.changes).to include(
        an_object_having_attributes(kind: 'removed', element_class: 'HeaderElement', path: 'header[1]')
      )
    end
  end

  describe '.resolve' do
    it 'resolves a path to the element it addresses' do
      doc = adoc("= Doc\n\n== One\n\npara\n")

      expect(described_class.resolve(doc, 'section[1]').title).to eq('One')
      expect(described_class.resolve(doc, 'section[1]/paragraph[1]').flat_text).to eq('para')
      expect(described_class.resolve(doc, 'document').class).to eq(Ceradoc::CoreModel::DocumentElement)
      expect(described_class.resolve(doc, 'section[2]')).to be_nil
      expect(described_class.resolve(doc, 'not a path')).to be_nil
    end

    it 'resolves every path the report emits, with the query API selector spelling' do
      new_doc = adoc("= Doc\n\n== One\n\nchanged\n\n* one\n* two\n")

      report = described_class.compare(adoc("= Doc\n\n== One\n\noriginal\n\n* one\n"),
                                       new_doc)

      expect(report.changed?).to be(true)
      report.changes.each do |change|
        element = described_class.resolve(new_doc, change.path)
        expect(element).not_to be_nil
        name = change.path.split('/').last.sub(/\[\d+\]\z/, '')
        expect(Ceradoc::Query::Selector.parse(name).matches?(element)).to be(true)
      end
    end
  end

  describe 'JSON serialization' do
    it 'round-trips the typed report through JSON' do
      report = described_class.compare(adoc("= Doc\n\none\n"), adoc("= Doc\n\ntwo\n"))

      parsed = Ceradoc::Diff::Report.from_json(report.to_json)

      expect(parsed).to eq(report)
      expect(parsed.changed?).to be(true)
      expect(parsed.changes.first.path).to eq('paragraph[1]')
      expect(parsed.changes.first.kind).to eq('changed')
    end

    it 'emits the empty changes collection on the wire' do
      report = described_class.compare(adoc("= Doc\n\none\n"), adoc("= Doc\n\none\n"))

      expect(JSON.parse(report.to_json)).to eq('changes' => [])
      expect(Ceradoc::Diff::Report.from_json(report.to_json).changed?).to be(false)
    end
  end

  describe 'Ceradoc.diff facade' do
    it 'accepts two CoreModels' do
      report = Ceradoc.diff(adoc("= Doc\n\none\n"), adoc("= Doc\n\ntwo\n"))

      expect(report.changes.map(&:path)).to eq(['paragraph[1]'])
    end

    it 'accepts source text with from_a and from_b' do
      report = Ceradoc.diff("= Doc\n\none\n", "= Doc\n\ntwo\n",
                            from_a: :asciidoc, from_b: :asciidoc)

      expect(report.changes.map(&:path)).to eq(['paragraph[1]'])
    end

    it 'accepts file paths and detects their formats' do
      Dir.mktmpdir('ceradoc_diff_spec') do |dir|
        old_path = File.join(dir, 'old.adoc')
        new_path = File.join(dir, 'new.adoc')
        File.write(old_path, "= Doc\n\none\n")
        File.write(new_path, "= Doc\n\ntwo\n")

        report = Ceradoc.diff(old_path, new_path)

        expect(report.changes.map(&:path)).to eq(['paragraph[1]'])
      end
    end

    it 'raises for text input without a format' do
      expect { Ceradoc.diff('one', 'two') }.to raise_error(ArgumentError)
    end
  end
end
