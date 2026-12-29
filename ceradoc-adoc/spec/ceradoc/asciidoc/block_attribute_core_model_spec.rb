# frozen_string_literal: true

require 'spec_helper'

# AsciiDoc block attribute lists and reviewer annotation attributes stay on
# the CoreModel and round-trip (ceradoc/ceradoc-rs#62,
# ceradoc/ceradoc-ruby#750 points 2 and 3): `parse -> serialize -> parse`
# must yield the same CoreModel in both serializer lanes — the engine lane
# and the pure-Ruby serializer — and the attribute list must be re-emitted.
RSpec.describe 'AsciiDoc block attributes on the CoreModel' do
  def parse(text)
    Ceradoc.parse(text, format: :asciidoc)
  end

  def ruby_lane(core)
    adoc = Ceradoc::AsciiDoc::Transform::FromCoreModel.transform(core)
    Ceradoc::AsciiDoc::Serializer.serialize(adoc)
  end

  def engine_lane(core)
    return nil unless Ceradoc::Native.available?

    Ceradoc::AsciiDoc.native_serialize_document(core, {})
  end

  # Both lanes agree on the serialized text, the text re-parses to the same
  # model, and serializing again reproduces the text.
  def expect_round_trip(text)
    core = parse(text)
    ruby = ruby_lane(core)
    engine = engine_lane(core)
    expect(ruby).to eq(engine) if engine
    [ruby, engine].compact.uniq.each do |serialized|
      reparsed = parse(serialized)
      diff = Ceradoc::Diff.compare(core, reparsed)
      expect(diff).not_to be_changed, "model changed across #{serialized.inspect}"
    end
    [core, ruby]
  end

  describe 'paragraph block attribute lists' do
    it 'keeps a [example] style on the paragraph' do
      source = "=== attribute\n\ninherent characteristic\n\n" \
               "[example]\nVisual acuity; sensitivity to others; openness.\n"
      core, text = expect_round_trip(source)

      para = core.children.first.children.last
      expect(para).to be_a(Ceradoc::CoreModel::ParagraphBlock)
      expect(para.block_semantic_type).to eq('example')
      expect(text).to include("[example]\nVisual acuity; sensitivity to others; openness.")
    end

    it 'keeps a [%unnumbered] style on the paragraph' do
      core, text = expect_round_trip("[%unnumbered]\nA paragraph.\n")

      para = core.children.first
      expect(para).to be_a(Ceradoc::CoreModel::ParagraphBlock)
      expect(para.block_semantic_type).to eq('%unnumbered')
      expect(text).to include("[%unnumbered]\nA paragraph.")
    end

    it 'keeps a named [align=center] attribute on the paragraph' do
      core, text = expect_round_trip("[align=center]\nA centered paragraph.\n")

      para = core.children.first
      expect(para).to be_a(Ceradoc::CoreModel::ParagraphBlock)
      expect(para.attr('align')).to eq('center')
      expect(text).to include("[align=center]\nA centered paragraph.")
    end

    it 'keeps the compact [#id.role] header on the paragraph' do
      core, text = expect_round_trip("[#myid.myrole]\nA role paragraph.\n")

      para = core.children.first
      expect(para).to be_a(Ceradoc::CoreModel::ParagraphBlock)
      expect(para.id).to eq('myid.myrole')
      expect(text).to include("[[myid.myrole]]\nA role paragraph.")
    end
  end

  describe 'delimited block attribute lists' do
    it 'keeps residual attributes of a recognised [example] style block' do
      core, text = expect_round_trip("[example,align=center]\n====\nAn example.\n====\n")

      block = core.children.first
      expect(block).to be_a(Ceradoc::CoreModel::ExampleBlock)
      expect(block.attr('align')).to eq('center')
      expect(text).to include("[align=center]\n====\nAn example.\n====")
    end

    it 'keeps extra attributes of an admonition block' do
      core, text = expect_round_trip("[NOTE,align=center]\n====\nA note.\n====\n")

      block = core.children.first
      expect(block).to be_a(Ceradoc::CoreModel::AnnotationBlock)
      expect(block.annotation_type).to eq('NOTE')
      expect(block.attr('align')).to eq('center')
      expect(text).to include('[NOTE,align=center]')
    end
  end

  describe 'reviewer annotation attributes (#750 point 2)' do
    it 'keeps reviewer, from, to and date on the ReviewerBlock' do
      source = "[[c1]]\n[reviewer=Bob,from=2020-01-01,to=2020-02-01,date=2020-01-15]\n" \
               "****\nReview comment.\n****\n"
      core, text = expect_round_trip(source)

      block = core.children.first
      expect(block).to be_a(Ceradoc::CoreModel::ReviewerBlock)
      expect(block.id).to eq('c1')
      expect(block.annotation_type).to eq('reviewer')
      expect(block.annotation_label).to eq('Bob')
      expect(block.attr('reviewer')).to eq('Bob')
      expect(block.attr('from')).to eq('2020-01-01')
      expect(block.attr('to')).to eq('2020-02-01')
      expect(block.attr('date')).to eq('2020-01-15')
      expect(text).to include('[reviewer=Bob,from=2020-01-01,to=2020-02-01,date=2020-01-15]')
    end

    it 'keeps a reviewer-only annotation unchanged' do
      core, text = expect_round_trip("[reviewer=ISO,from=bib,to=bib]\n****\n* A comment\n****\n")
      # A reviewer attribute list requires reviewer first; from/to travel
      # alongside it.
      block = core.children.first
      expect(block).to be_a(Ceradoc::CoreModel::ReviewerBlock)
      expect(block.annotation_label).to eq('ISO')
      expect(block.attr('from')).to eq('bib')
      expect(block.attr('to')).to eq('bib')
      expect(text).to include('[reviewer=ISO,from=bib,to=bib]')
    end
  end
end
