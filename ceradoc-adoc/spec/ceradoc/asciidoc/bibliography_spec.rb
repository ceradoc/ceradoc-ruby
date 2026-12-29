# frozen_string_literal: true

require 'spec_helper'

# #585: a [bibliography] section parses into a typed CoreModel::Bibliography
# with one BibliographyEntry per `* [[[anchor,docid]]], ref text` item, so
# citations can join entries through the model instead of over text.
RSpec.describe 'AsciiDoc bibliography entries' do
  def bibliographies(node)
    found = []
    found << node if node.is_a?(Ceradoc::CoreModel::Bibliography)
    Array(node.respond_to?(:children) ? node.children : []).each do |child|
      found.concat(bibliographies(child)) if child.is_a?(Ceradoc::CoreModel::Base)
    end
    found
  end

  def entry_of(node)
    bibliographies(node).first.entries.first
  end

  let(:adoc) do
    <<~ADOC
      [bibliography]
      == Bibliography

      * [[[bib1,ISO 32000-2]]], _Document management — Portable document format_
      * [[[bib2,ISO 16684-1]]], _Graphic technology — Extensible metadata platform_
    ADOC
  end

  let(:doc) { Ceradoc.parse(adoc, format: :asciidoc) }

  it 'lifts the section into a CoreModel::Bibliography with typed entries' do
    bib = bibliographies(doc).first

    expect(bib).not_to be_nil
    expect(bib.title).to eq('Bibliography')
    expect(bib.entries.map(&:anchor_name)).to eq(%w[bib1 bib2])
    expect(bib.entries.map(&:document_id)).to eq(['ISO 32000-2', 'ISO 16684-1'])
  end

  it 'flattens the inline ref text to the rendered text' do
    expect(bibliographies(doc).first.entries.first.ref_text)
      .to eq('Document management — Portable document format')
  end

  # #750: the entry keeps the inline markup as typed CoreModel nodes.
  it 'keeps emphasis as a typed child on the entry' do
    children = entry_of(doc).children

    expect(children.map(&:class)).to eq([Ceradoc::CoreModel::ItalicElement])
    expect(children.first.content).to eq('Document management — Portable document format')
    expect(children.first.constraint).to eq('constrained')
  end

  it 'keeps bold, italic, code, link and span as typed children' do
    source = <<~ADOC
      [bibliography]
      == Bibliography

      * [[[mix,ISO 1]]], *Bold*, _italic_, `mono`, https://example.com[link] and [smallcap]#Small#.
    ADOC
    children = entry_of(Ceradoc.parse(source, format: :asciidoc)).children

    expected_classes = [
      Ceradoc::CoreModel::BoldElement,
      Ceradoc::CoreModel::TextContent,
      Ceradoc::CoreModel::ItalicElement,
      Ceradoc::CoreModel::TextContent,
      Ceradoc::CoreModel::MonospaceElement,
      Ceradoc::CoreModel::TextContent,
      Ceradoc::CoreModel::LinkElement,
      Ceradoc::CoreModel::TextContent,
      Ceradoc::CoreModel::SpanElement,
      Ceradoc::CoreModel::TextContent
    ]
    expect(children.map(&:class)).to eq(expected_classes)
    expect(children[0].content).to eq('Bold')
    expect(children[2].content).to eq('italic')
    expect(children[4].content).to eq('mono')
    expect(children[6].content).to eq('link')
    expect(children[6].target).to eq('https://example.com')
    expect(children[8].content).to eq('Small')
    expect(children[8].element_attributes.first.value).to eq('smallcap')
  end

  it 'accepts an entry without a document_id' do
    nested = "= Doc\n\n== Normative references\n\n[bibliography]\n== Bibliography\n\n* [[[bib3]]], Title\n"
    entry = bibliographies(Ceradoc.parse(nested, format: :asciidoc)).first.entries.first

    expect([entry.anchor_name, entry.document_id, entry.ref_text]).to eq(['bib3', nil, 'Title'])
    expect(entry.children.map(&:class)).to eq([Ceradoc::CoreModel::TextContent])
  end

  it 'serializes the inline markup back to the canonical AsciiDoc form' do
    canonical = <<~ADOC
      [bibliography]
      == Bibliography

      * [[[bib1,ISO 32000-2]]], _Document management — Portable document format_
      * [[[bib2,ISO 16684-1]]], _Graphic technology — Extensible metadata platform_
    ADOC

    expect(Ceradoc.serialize(doc, to: :asciidoc)).to eq(canonical)
  end

  it 'round-trips the inline markup through parse → serialize → parse' do
    reparsed = Ceradoc.parse(Ceradoc.serialize(doc, to: :asciidoc), format: :asciidoc)

    expect(entry_of(reparsed).children.map(&:class))
      .to eq(entry_of(doc).children.map(&:class))
    expect(entry_of(reparsed).children.first.content)
      .to eq('Document management — Portable document format')
    expect(entry_of(reparsed).ref_text).to eq(entry_of(doc).ref_text)
  end

  it 'keeps the inline markup through CoreModel JSON' do
    json = doc.to_json

    expect(json).to include('"type":"ItalicElement"')
    rebuilt = Ceradoc::CoreModel::DocumentElement.from_json(json)
    entry = entry_of(rebuilt)
    expect(entry.children.map(&:class)).to eq([Ceradoc::CoreModel::ItalicElement])
    expect(entry.children.first.content).to eq('Document management — Portable document format')
    expect(entry.ref_text).to eq('Document management — Portable document format')
  end
end
