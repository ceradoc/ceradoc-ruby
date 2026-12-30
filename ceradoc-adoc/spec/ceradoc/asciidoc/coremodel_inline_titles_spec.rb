# frozen_string_literal: true

require 'spec_helper'

# Inline anchors, AsciiDoc index terms, the {{concept}} and inherit: macros and
# typed section-title children through the AsciiDoc CoreModel: the Metanorma
# syntax is read by the parser (metanorma/mxg#66).
RSpec.describe 'AsciiDoc CoreModel inline anchors, macros and title children' do
  def parse(text)
    Ceradoc.parse(text, format: :asciidoc)
  end

  def section_of(core)
    core.children.find { |c| c.is_a?(Ceradoc::CoreModel::SectionElement) }
  end

  def paragraph_of(core)
    section_of(core).children.find do |c|
      c.is_a?(Ceradoc::CoreModel::ParagraphBlock)
    end
  end

  describe 'section and document title children' do
    it 'carries the inline children of a section title' do
      core = parse("= T\n\n== AnyFeature (from <<iso19109>>)\n\ntext\n")
      section = section_of(core)
      expect(section.title).to eq('AnyFeature (from <<iso19109>>)')
      kids = section.title_children
      expect(kids.map(&:class)).to eq([
                                        Ceradoc::CoreModel::TextContent,
                                        Ceradoc::CoreModel::CrossReferenceElement,
                                        Ceradoc::CoreModel::TextContent
                                      ])
      expect(kids[1].target).to eq('iso19109')
    end

    it 'gives a plain title only its text child' do
      core = parse("= T\n\n== Plain title\n\ntext\n")
      section = section_of(core)
      expect(section.title).to eq('Plain title')
      expect(section.title_children.map(&:class)).to eq([
                                                          Ceradoc::CoreModel::TextContent
                                                        ])
      expect(section.title_children.first.text).to eq('Plain title')
    end

    it 'carries the inline children of a document title' do
      core = parse("= Spec (see <<iso19109>>)\n\ntext\n")
      header = core.children.find do |c|
        c.is_a?(Ceradoc::CoreModel::HeaderElement)
      end
      expect(header.title_children.map(&:class)).to eq([
                                                         Ceradoc::CoreModel::TextContent,
                                                         Ceradoc::CoreModel::CrossReferenceElement,
                                                         Ceradoc::CoreModel::TextContent
                                                       ])
    end
  end

  describe 'inline anchors and macros inside emphasis' do
    it 'keeps the surrounding text around an inline anchor' do
      core = parse("= T\n\n== S\n\nbefore *bold [[mark]] text* after\n")
      para = paragraph_of(core)
      expect(para.children.map(&:class)).to eq([
                                                 Ceradoc::CoreModel::TextContent,
                                                 Ceradoc::CoreModel::BoldElement,
                                                 Ceradoc::CoreModel::TextContent
                                               ])
      expect(para.children[0].text).to eq('before ')
      expect(para.children[2].text).to eq(' after')

      bold = para.children[1]
      expect(bold.content).to eq('bold [[mark]] text')
      expect(bold.children.map(&:class)).to eq([
                                                 Ceradoc::CoreModel::TextContent,
                                                 Ceradoc::CoreModel::InlineElement,
                                                 Ceradoc::CoreModel::TextContent
                                               ])
      anchor = bold.children[1]
      expect(anchor.format_type).to eq('anchor')
      expect(anchor.target).to eq('mark')
      expect(bold.children[0].text).to eq('bold ')
      expect(bold.children[2].text).to eq(' text')
    end

    it 'keeps the surrounding text around a stem macro' do
      core = parse("= T\n\n== S\n\na *b stem:[m * n] c* d\n")
      para = paragraph_of(core)
      bold = para.children.find do |c|
        c.is_a?(Ceradoc::CoreModel::BoldElement)
      end
      expect(bold.children.map(&:class)).to eq([
                                                 Ceradoc::CoreModel::TextContent,
                                                 Ceradoc::CoreModel::StemElement,
                                                 Ceradoc::CoreModel::TextContent
                                               ])
      expect(bold.children[2].text).to eq(' c')
    end
  end

  describe 'index terms' do
    it 'parses visible, concealed, range and targeted index terms' do
      core = parse(<<~ADOC)
        = T

        == S

        A ((visible term)) B (((concealed term))) C index-range:see[range] D index:see[primary,target] E ((second (stem:[m]))) end.
      ADOC
      para = paragraph_of(core)
      elements = para.children.grep(Ceradoc::CoreModel::InlineElement)
      expect(elements.size).to eq(5)

      expect(elements[0].format_type).to eq('index-visible')
      expect(elements[0].content).to eq('visible term')
      expect(elements[1].format_type).to eq('index-concealed')
      expect(elements[1].content).to eq('concealed term')
      expect(elements[2].format_type).to eq('index-range')
      expect(elements[2].target).to eq('see')
      expect(elements[2].content).to eq('range')
      expect(elements[3].format_type).to eq('index')
      expect(elements[3].target).to eq('see')
      expect(elements[4].format_type).to eq('index-visible')
      expect(elements[4].content).to eq('second (stem:[m])')

      text = para.children.grep(Ceradoc::CoreModel::TextContent)
                 .map(&:text).join
      expect(text).to eq('A  B  C  D  E  end.')
    end
  end

  describe 'concept and inherit macros' do
    it 'parses {{term,display}} and inherit:[...] as typed inline elements' do
      core = parse("= T\n\n== S\n\nA {{term,display}} B inherit:[<<ref1>>] end.\n")
      para = paragraph_of(core)
      elements = para.children.reject do |c|
        c.is_a?(Ceradoc::CoreModel::TextContent)
      end
      expect(elements.size).to eq(2)

      expect(elements[0]).to be_a(Ceradoc::CoreModel::TermElement)
      expect(elements[0].format_type).to eq('term')
      expect(elements[0].content).to eq('term,display')

      expect(elements[1]).to be_a(Ceradoc::CoreModel::InlineElement)
      expect(elements[1].format_type).to eq('inherit')
      expect(elements[1].content).to eq('<<ref1>>')
      expect(elements[1].children.map(&:class)).to eq([
                                                        Ceradoc::CoreModel::CrossReferenceElement
                                                      ])
    end
  end

  describe 'paragraphs inside delimited blocks' do
    it 'keeps a list marker after a paragraph line as paragraph text' do
      core = parse(<<~ADOC)
        = T

        [NOTE]
        ====
        This Technical Report distinguishes four translation types:
        * one way ODF to OOXML translation;
        * round trip.
        ====
      ADOC
      note = core.children.find do |c|
        c.is_a?(Ceradoc::CoreModel::AnnotationBlock)
      end
      expect(note.children.size).to eq(1)
      para = note.children.first
      expect(para).to be_a(Ceradoc::CoreModel::ParagraphBlock)
      expect(para.content).to eq(
        'This Technical Report distinguishes four translation types: ' \
        '* one way ODF to OOXML translation; * round trip.'
      )
    end

    it 'keeps the anchor of a headed paragraph inside a delimited block' do
      core = parse(<<~ADOC)
        = T

        [NOTE]
        ====
        [[_note_anchor]]
        Note text here.
        ====
      ADOC
      note = core.children.find do |c|
        c.is_a?(Ceradoc::CoreModel::AnnotationBlock)
      end
      expect(note.children.size).to eq(1)
      para = note.children.first
      expect(para).to be_a(Ceradoc::CoreModel::ParagraphBlock)
      expect(para.id).to eq('_note_anchor')
      expect(para.content).to eq('Note text here.')
    end
  end
end
