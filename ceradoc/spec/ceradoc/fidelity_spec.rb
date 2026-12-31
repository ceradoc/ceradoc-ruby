# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ceradoc::Fidelity do
  let(:note_doc) do
    <<~ADOC
      = Doc

      [NOTE]
      ====
      This is a note.
      ====

      After.
    ADOC
  end

  def adoc(text)
    Ceradoc.parse(text, format: :asciidoc)
  end

  describe '.report' do
    it 'reports a dropped construct with path, source line and reason' do
      report = described_class.report(note_doc, from: :asciidoc, to: :markdown)

      expect(report.source_format).to eq('asciidoc')
      expect(report.target_format).to eq('markdown')
      expect(report.lossless).to be(false)
      expect(report.lossless?).to be(false)
      expect(report.lossy?).to be(true)

      loss = report.dropped.find { |candidate| candidate.element_class == 'AnnotationBlock' }
      expect(loss).not_to be_nil
      expect(loss.path).to eq('annotation_block[1]')
      expect(loss.treatment).to eq('dropped')
      expect(loss.dropped?).to be(true)
      expect(loss.source_line).to eq(3)
      expect(loss.reason).to include('not present in the re-parsed markdown output')
      expect(loss.reason).to include('This is a note.')
      expect(loss.to_s).to start_with('- annotation_block[1] (AnnotationBlock) line 3:')
    end

    it 'reports a changed construct as downgraded with the before and after text' do
      report = described_class.report("Body with footnote:[the note].\n",
                                      from: :asciidoc, to: :markdown)

      loss = report.downgraded.find { |candidate| candidate.path == 'paragraph[1]' }
      expect(loss).not_to be_nil
      expect(loss.element_class).to eq('ParagraphBlock')
      expect(loss.treatment).to eq('downgraded')
      expect(loss.source_line).to eq(1)
      expect(loss.reason).to include('"Body with the note." → "Body with')
    end

    it 'reports a lossless same-format conversion with no losses' do
      report = described_class.report("= Doc\n\nBody.\n", from: :asciidoc, to: :asciidoc)

      expect(report.lossless).to be(true)
      expect(report.lossless?).to be(true)
      expect(report.lossy?).to be(false)
      expect(report.unknown?).to be(false)
      expect(report.losses).to eq([])
      expect(report.summary.total).to eq(0)
      expect(report.note).to be_nil
      expect(report.to_s).to eq('fidelity: asciidoc -> asciidoc: lossless')
    end

    it 'accepts a parsed CoreModel and an already-serialized output' do
      core = adoc("= Doc\n\nBody.\n")
      output = Ceradoc.serialize(core, to: :asciidoc)

      report = described_class.report(core, from: :asciidoc, to: :asciidoc, output: output)

      expect(report.lossless?).to be(true)
    end

    it 'reports the summary counts by treatment' do
      report = described_class.report(note_doc, from: :asciidoc, to: :markdown)

      expect(report.summary.dropped).to eq(report.dropped.size)
      expect(report.summary.downgraded).to eq(report.downgraded.size)
      expect(report.summary.added).to eq(report.added.size)
      expect(report.summary.total).to eq(report.losses.size)
    end

    it 'reports target-side elements as added' do
      report = described_class.report("= Doc\n\n[NOTE]\n====\nThis is a note.\n====\n",
                                      from: :asciidoc, to: :markdown)

      expect(report.added).not_to be_empty
      added = report.added.first
      expect(added.treatment).to eq('added')
      expect(added.added?).to be(true)
      expect(added.source_line).to be_nil
      expect(added.reason).to include('present only in the re-parsed markdown output')
    end

    it 'reports an unparseable target as unknown with a typed note' do
      report = described_class.report("= Doc\n\nBody.\n", from: :asciidoc, to: :oscal)

      expect(report.lossless).to be_nil
      expect(report.lossless?).to be(false)
      expect(report.unknown?).to be(true)
      expect(report.losses).to eq([])
      expect(report.lossy?).to be(false)
      expect(report.note).to include('oscal')
      expect(report.note).to include('cannot be re-parsed')
      expect(report.to_s).to include('unknown')
    end

    it 're-parses a Mirror JSON target now that Mirror has a parse lane' do
      report = described_class.report("= Doc\n\nBody.\n", from: :asciidoc, to: :mirror_json)

      expect(report.unknown?).to be(false)
      expect(report.lossless).not_to be_nil
      expect(report.note).to be_nil
    end

    it 're-parses a Mirror YAML target' do
      report = described_class.report("= Doc\n\nBody.\n", from: :asciidoc, to: :mirror_yaml)

      expect(report.unknown?).to be(false)
      expect(report.lossless).not_to be_nil
    end

    it 'reports a non-text target output as unknown' do
      report = described_class.report("= Doc\n\nBody.\n", from: :asciidoc, to: :docx)

      expect(report.unknown?).to be(true)
      expect(report.note).to include('not text')
    end
  end

  describe 'Fidelity::Loss and Fidelity::Report' do
    it 'round-trips a loss through JSON' do
      loss = Ceradoc::Fidelity::Loss.new(
        path: 'header[1]', element_class: 'HeaderElement', source_line: 1,
        treatment: 'dropped',
        reason: 'not present in the re-parsed markdown output (was "Doc")'
      )

      parsed = Ceradoc::Fidelity::Loss.from_json(loss.to_json)

      expect(parsed).to eq(loss)
      expect(parsed.dropped?).to be(true)
      expect(parsed.to_s).to eq(
        '- header[1] (HeaderElement) line 1: not present in the re-parsed markdown output (was "Doc")'
      )
    end

    it 'round-trips the typed report through JSON' do
      report = described_class.report(note_doc, from: :asciidoc, to: :markdown)

      parsed = Ceradoc::Fidelity::Report.from_json(report.to_json)

      expect(parsed).to eq(report)
      expect(parsed.lossless?).to be(false)
      expect(parsed.losses.map(&:path)).to eq(report.losses.map(&:path))
      expect(parsed.summary).to eq(report.summary)
    end

    it 'emits the lossless flag, empty losses and summary on the wire' do
      report = described_class.report("= Doc\n\nBody.\n", from: :asciidoc, to: :asciidoc)

      expect(JSON.parse(report.to_json)).to eq(
        'source_format' => 'asciidoc',
        'target_format' => 'asciidoc',
        'lossless' => true,
        'losses' => [],
        'summary' => { 'dropped' => 0, 'downgraded' => 0, 'added' => 0, 'total' => 0 }
      )
    end

    it 'emits null lossless and the note for an unknown report' do
      report = described_class.report("= Doc\n\nBody.\n", from: :asciidoc, to: :oscal)

      json = JSON.parse(report.to_json)

      expect(json['lossless']).to be_nil
      expect(json['losses']).to eq([])
      expect(json['note']).to include('cannot be re-parsed')
      expect(Ceradoc::Fidelity::Report.from_json(report.to_json)).to eq(report)
    end

    it 'does not count an added loss as a loss' do
      added = Ceradoc::Fidelity::Loss.new(
        path: 'paragraph[1]', element_class: 'ParagraphBlock', treatment: 'added',
        reason: 'present only in the re-parsed markdown output'
      )
      dropped = Ceradoc::Fidelity::Loss.new(
        path: 'header[1]', element_class: 'HeaderElement', treatment: 'dropped',
        reason: 'not present in the re-parsed markdown output'
      )

      expect(Ceradoc::Fidelity::Report.lossless_for([added])).to be(true)
      expect(Ceradoc::Fidelity::Report.lossless_for([added, dropped])).to be(false)
    end
  end
end
