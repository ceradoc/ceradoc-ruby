# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'fileutils'
require 'ceradoc/rst'

RSpec.describe Ceradoc::Fingerprint do
  def adoc(text)
    Ceradoc.parse(text, format: :asciidoc)
  end

  def markdown(text)
    Ceradoc.parse(text, format: :markdown)
  end

  def rst(text)
    Ceradoc.parse(text, format: :rst)
  end

  describe '.of' do
    it 'returns a lowercase SHA-256 hex digest' do
      fingerprint = described_class.of("= Doc\n\nBody.\n", from: :asciidoc)

      expect(fingerprint).to match(/\A[0-9a-f]{64}\z/)
    end

    it 'gives the same fingerprint for the same input' do
      text = "= Doc\n\nBody.\n"

      first = described_class.of(text, from: :asciidoc)
      second = described_class.of(text, from: :asciidoc)

      expect(first).to eq(second)
    end

    it 'accepts a CoreModel' do
      text = "= Doc\n\nBody.\n"

      expect(described_class.of(adoc(text))).to eq(described_class.of(text, from: :asciidoc))
    end

    it 'is callable through .call' do
      text = "= Doc\n\nBody.\n"

      expect(described_class.call(text, from: :asciidoc))
        .to eq(described_class.of(text, from: :asciidoc))
    end

    it 'leaves the fingerprint unchanged by a formatting-only change' do
      text = "= Title\n\n\n\n\npara\n\n== Section\n\nbody\n"
      formatted = Ceradoc::Formatter.format(text, format: :asciidoc)

      expect(formatted).not_to eq(text)
      expect(described_class.of(text, from: :asciidoc))
        .to eq(described_class.of(formatted, from: :asciidoc))
    end

    it 'ignores the volatile source_line position metadata' do
      near = Ceradoc::CoreModel::DocumentElement.new(
        children: [Ceradoc::CoreModel::ParagraphBlock.new(content: 'Body.', source_line: 1)]
      )
      far = Ceradoc::CoreModel::DocumentElement.new(
        children: [Ceradoc::CoreModel::ParagraphBlock.new(content: 'Body.', source_line: 40)]
      )

      expect(described_class.of(near)).to eq(described_class.of(far))
    end

    it 'ignores source_line on a parsed document' do
      first = adoc("= Doc\n\nBody.\n")
      second = adoc("= Doc\n\n\n\nBody.\n")

      expect(first.children.last.source_line).not_to eq(second.children.last.source_line)
      expect(described_class.of(first)).to eq(described_class.of(second))
    end

    it 'changes the fingerprint when the content changes' do
      expect(described_class.of("= Doc\n\nOne.\n", from: :asciidoc))
        .not_to eq(described_class.of("= Doc\n\nTwo.\n", from: :asciidoc))
      expect(described_class.of("= Doc\n\nBody.\n", from: :asciidoc))
        .not_to eq(described_class.of("= Other\n\nBody.\n", from: :asciidoc))
    end

    it 'gives the same fingerprint for a document and its lossless conversion' do
      md_text = "Intro paragraph.\n\n- one\n- two\n"
      rst_text = Ceradoc.convert(md_text, from: :markdown, to: :rst)

      expect(Ceradoc::Diff.compare(markdown(md_text), rst(rst_text)).changed?).to be(false)
      expect(described_class.of(md_text, from: :markdown))
        .to eq(described_class.of(rst_text, from: :rst))
    end

    it 'gives different fingerprints when the conversion changed the hub content' do
      adoc_text = "= Doc\n\nBody.\n"
      md_text = Ceradoc.convert(adoc_text, from: :asciidoc, to: :markdown)

      expect(Ceradoc::Diff.compare(adoc(adoc_text), markdown(md_text)).changed?).to be(true)
      expect(described_class.of(adoc_text, from: :asciidoc))
        .not_to eq(described_class.of(md_text, from: :markdown))
    end

    it 'accepts a file path and detects the format from the extension' do
      Dir.mktmpdir('ceradoc_fingerprint_spec') do |dir|
        path = File.join(dir, 'doc.adoc')
        File.write(path, "= Doc\n\nBody.\n")

        expect(described_class.of(path))
          .to eq(described_class.of("= Doc\n\nBody.\n", from: :asciidoc))
      end
    end

    it 'takes an explicit format for a path with no detectable extension' do
      Dir.mktmpdir('ceradoc_fingerprint_spec') do |dir|
        path = File.join(dir, 'doc.txt')
        File.write(path, "= Doc\n\nBody.\n")

        expect(described_class.of(path, from: :asciidoc))
          .to eq(described_class.of("= Doc\n\nBody.\n", from: :asciidoc))
      end
    end

    it 'raises for text input without a format' do
      expect { described_class.of('some text') }.to raise_error(ArgumentError, /format/)
    end

    it 'raises for an input that is neither a CoreModel nor a String' do
      expect { described_class.of(42) }.to raise_error(ArgumentError)
    end
  end

  describe 'Ceradoc.fingerprint facade' do
    it 'accepts a CoreModel' do
      core = adoc("= Doc\n\nBody.\n")

      expect(Ceradoc.fingerprint(core)).to eq(described_class.of(core))
    end

    it 'accepts source text with from' do
      text = "= Doc\n\nBody.\n"

      expect(Ceradoc.fingerprint(text, from: :asciidoc))
        .to eq(described_class.of(text, from: :asciidoc))
    end

    it 'accepts file paths and detects their formats' do
      Dir.mktmpdir('ceradoc_fingerprint_spec') do |dir|
        path = File.join(dir, 'doc.adoc')
        File.write(path, "= Doc\n\nBody.\n")

        expect(Ceradoc.fingerprint(path))
          .to eq(Ceradoc.fingerprint("= Doc\n\nBody.\n", from: :asciidoc))
      end
    end

    it 'raises for text input without a format' do
      expect { Ceradoc.fingerprint('some text') }.to raise_error(ArgumentError)
    end
  end

  describe 'JSON report' do
    let(:entry) do
      Ceradoc::Fingerprint::Entry.new(path: 'a.adoc', fingerprint: 'f' * 64, format: 'asciidoc')
    end

    it 'prints the fingerprint and path separated by two spaces per file' do
      report = Ceradoc::Fingerprint::Report.new(files: [entry])

      expect(report.to_s).to eq("#{'f' * 64}  a.adoc")
    end

    it 'joins several entries one per line' do
      other = Ceradoc::Fingerprint::Entry.new(path: 'b.md', fingerprint: '0' * 64, format: 'markdown')
      report = Ceradoc::Fingerprint::Report.new(files: [entry, other])

      expect(report.to_s).to eq("#{'f' * 64}  a.adoc\n#{'0' * 64}  b.md")
    end

    it 'emits the files collection with path, fingerprint and format' do
      report = Ceradoc::Fingerprint::Report.new(files: [entry])

      expect(JSON.parse(report.to_json)).to eq(
        'files' => [
          { 'path' => 'a.adoc', 'fingerprint' => 'f' * 64, 'format' => 'asciidoc' }
        ]
      )
    end

    it 'round-trips the typed report through JSON' do
      report = Ceradoc::Fingerprint::Report.new(files: [entry])

      expect(Ceradoc::Fingerprint::Report.from_json(report.to_json)).to eq(report)
    end

    it 'emits the empty files collection on the wire' do
      report = Ceradoc::Fingerprint::Report.new

      expect(JSON.parse(report.to_json)).to eq('files' => [])
      expect(Ceradoc::Fingerprint::Report.from_json(report.to_json)).to eq(report)
    end
  end
end
