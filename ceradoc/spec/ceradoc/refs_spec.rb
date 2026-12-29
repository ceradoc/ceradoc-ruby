# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'fileutils'
require 'json'

RSpec.describe Ceradoc::Refs do
  let(:temp_dir) { Dir.mktmpdir('ceradoc_refs_spec') }

  after do
    FileUtils.remove_entry(temp_dir) if File.directory?(temp_dir)
  end

  def write(name, text)
    path = File.join(temp_dir, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
    path
  end

  def touch(name)
    write(name, '')
  end

  def clean_document_set
    doc = write('clean.adoc', <<~ADOC)
      = Clean

      [[intro]]
      == Intro

      See <<intro>>, xref:intro[Intro] and xref:other.adoc#other[Other].

      image::img/logo.png[Logo]

      include::parts/included.adoc[]
    ADOC
    touch('img/logo.png')
    write('parts/included.adoc', "[[part]]\n== Part\n\nSee <<intro>>.\n")
    other = write('other.adoc', "[[other]]\n== Other\n")
    [doc, other]
  end

  describe '.check' do
    it 'returns an empty report for a clean document set' do
      sources = clean_document_set

      report = described_class.check(sources)

      expect(report).to be_empty
      expect(report).to be_clean
      expect(report.size).to eq(0)
      expect(report.to_s).to eq('')
    end

    it 'reports an unresolved <<anchor>> cross-reference' do
      path = write('doc.adoc', <<~ADOC)
        = Doc

        See <<missing-anchor>>.
      ADOC

      report = described_class.check(path)
      finding = report.findings.first

      expect(report.size).to eq(1)
      expect(finding).to be_unresolved_xref
      expect(finding.source).to eq(File.expand_path(path))
      expect(finding.line).to eq(3)
      expect(finding.target).to eq('missing-anchor')
      expect(finding.message).to include('missing-anchor')
    end

    it 'reports an unresolved xref:target[] macro from prose' do
      path = write('doc.adoc', <<~ADOC)
        = Doc

        See xref:missing-macro[Missing] in prose.
      ADOC

      report = described_class.check(path)
      finding = report.findings.first

      expect(report.size).to eq(1)
      expect(finding).to be_unresolved_xref
      expect(finding.line).to eq(3)
      expect(finding.target).to eq('missing-macro')
    end

    it 'ignores xref: macros in verbatim blocks' do
      path = write('doc.adoc', <<~ADOC)
        = Doc

        [source,asciidoc]
        ----
        xref:inside_source[]
        ----
      ADOC

      expect(described_class.check(path)).to be_empty
    end

    it 'resolves a cross-document reference through the document set' do
      doc = write('doc.adoc', <<~ADOC)
        = Doc

        See <<other.adoc#part>>.
      ADOC
      write('other.adoc', "[[part]]\n== Part\n")

      expect(described_class.check([doc, File.join(temp_dir, 'other.adoc')])).to be_empty
    end

    it 'reports a cross-document reference whose anchor is missing' do
      doc = write('doc.adoc', <<~ADOC)
        = Doc

        See xref:other.adoc#nope[Nope].
      ADOC
      write('other.adoc', "[[part]]\n== Part\n")

      report = described_class.check([doc, File.join(temp_dir, 'other.adoc')])
      finding = report.findings.first

      expect(report.size).to eq(1)
      expect(finding).to be_unresolved_xref
      expect(finding.target).to eq('other.adoc#nope')
    end

    it 'reports an unresolved include and keeps checking the rest' do
      path = write('doc.adoc', <<~ADOC)
        = Doc

        include::parts/gone.adoc[]

        See <<nowhere>>.
      ADOC

      report = described_class.check(path)
      kinds = report.findings.map(&:kind)

      expect(kinds).to contain_exactly('unresolved_include', 'unresolved_xref')
      include_finding = report.findings.find(&:unresolved_include?)
      expect(include_finding.source).to eq(File.expand_path(path))
      expect(include_finding.line).to eq(3)
      expect(include_finding.target).to eq('parts/gone.adoc')
      expect(include_finding.message).to include('parts/gone.adoc')
    end

    it 'collects anchors from included files and attributes findings to them' do
      doc = write('doc.adoc', <<~ADOC)
        = Doc

        See <<included-anchor>> and <<missing-anchor>>.

        include::part.adoc[]
      ADOC
      part = write('part.adoc', "[[included-anchor]]\n== Included\n\nSee <<still-missing>>.\n")

      report = described_class.check(doc)

      expect(report.findings.map(&:target)).to contain_exactly('missing-anchor', 'still-missing')
      included = report.findings.find { |f| f.target == 'still-missing' }
      expect(included.source).to eq(File.expand_path(part))
      expect(included.line).to eq(4)
    end

    it 'reports every explicit duplicate anchor after the first' do
      path = write('doc.adoc', <<~ADOC)
        = Doc

        [[dup]]
        == First

        [[dup]]
        == Second

        [#dup]
        == Third
      ADOC

      report = described_class.check(path)
      duplicates = report.findings.select(&:duplicate_anchor?)

      expect(duplicates.map(&:target)).to eq(%w[dup dup])
      expect(duplicates.map(&:line)).to eq([6, 9])
      expect(duplicates.first.message).to include('first defined at')
    end

    it 'does not report colliding generated section ids as duplicate anchors' do
      path = write('doc.adoc', "= Doc\n\n== Intro\n\n== Intro\n")

      expect(described_class.check(path)).to be_empty
    end

    it 'reports missing block and inline images' do
      path = write('doc.adoc', <<~ADOC)
        = Doc

        image::img/missing.png[Missing]

        image:inline.png[Inline]

        image::https://example.com/remote.png[Remote]
      ADOC

      report = described_class.check(path)
      missing = report.findings.select(&:missing_image?)

      expect(missing.map(&:target)).to eq(%w[img/missing.png inline.png])
      expect(missing.map(&:line)).to eq([3, 5])
      expect(missing.first.source).to eq(File.expand_path(path))
    end

    it 'honours the imagesdir document attribute' do
      path = write('doc.adoc', <<~ADOC)
        = Doc
        :imagesdir: assets

        image::logo.png[Logo]
      ADOC
      touch('assets/logo.png')

      expect(described_class.check(path)).to be_empty
    end

    it 'resolves included images against the document set root directory' do
      doc = write('doc.adoc', <<~ADOC)
        = Doc

        include::parts/section.adoc[]
      ADOC
      write('parts/section.adoc', "image::assets/logo.png[Logo]\n")
      touch('assets/logo.png')

      expect(described_class.check(doc)).to be_empty
    end

    it 'accepts an existing SourceGraph as the document set' do
      path = write('doc.adoc', "= Doc\n\nSee <<missing>>.\n")
      sidecar = Ceradoc::SourceGraph::Sidecar.new(File.join(temp_dir, 'cache'))
      graph = Ceradoc::SourceGraph.build([path], sidecar: sidecar)

      report = described_class.check(graph)

      expect(report.size).to eq(1)
      expect(report.findings.first.target).to eq('missing')
    end

    it 'groups findings by document in its text form' do
      first = write('first.adoc', "= First\n\nSee <<one>>.\n")
      second = write('second.adoc', "= Second\n\nimage::two.png[Two]\n")

      report = described_class.check([first, second])
      text = report.to_s

      expect(text.scan(File.expand_path(first)).length).to eq(1)
      expect(text.scan(File.expand_path(second)).length).to eq(1)
      expect(text).to include('[unresolved_xref]')
      expect(text).to include('[missing_image]')
    end

    it 'serializes the report as a typed JSON document' do
      path = write('doc.adoc', "= Doc\n\nSee <<missing>>.\n")

      report = described_class.check(path)
      data = JSON.parse(report.to_json)
      record = data['findings'].first

      expect(data.keys).to eq(['findings'])
      expect(record.keys).to contain_exactly('kind', 'source', 'line', 'target', 'message')
      expect(record['kind']).to eq('unresolved_xref')
      expect(record['line']).to eq(3)
      expect(Ceradoc::Refs::Report.from_json(report.to_json)).to eq(report)
    end

    it 'renders an empty findings collection for a clean set' do
      path = write('clean.adoc', "= Clean\n\nBody.\n")

      report = described_class.check(path)

      expect(JSON.parse(report.to_json)).to eq('findings' => [])
    end

    it 'checks the sealed AsciiDoc corpus document with anchors and includes' do
      root = File.expand_path('../../..', __dir__)
      corpus = File.join(root, 'roundtrip/corpus/iso/rice2023/document-en.adoc')

      expect(File.file?(corpus)).to be(true)
      expect(described_class.check(corpus)).to be_empty
    end
  end
end
