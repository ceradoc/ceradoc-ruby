# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'AsciiDoc footnote parsing' do
  def collect_nodes(node, wanted, out = [], seen = {}.compare_by_identity)
    return out unless node.is_a?(Ceradoc::CoreModel::Base)
    return out if seen[node]

    seen[node] = true
    out << node if node.is_a?(wanted)
    node.class.attributes.each_key do |name|
      Array(node.public_send(name)).each do |child|
        collect_nodes(child, wanted, out, seen) if child.is_a?(Ceradoc::CoreModel::Base)
      end
    end
    out
  end

  it 'keeps keyword words in a footnote body as text' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\nText footnote:nm[Body deprecated.] after.\n"
    )

    footnotes = collect_nodes(core, Ceradoc::CoreModel::FootnoteElement)
    expect(footnotes.size).to eq(1)
    expect(footnotes.first.target).to eq('nm')
    expect(footnotes.first.content).to eq('Body deprecated.')
    paragraph = collect_nodes(core, Ceradoc::CoreModel::ParagraphBlock).first
    expect(paragraph.content).to eq('Text Body deprecated. after.')
  end

  it 'keeps nested inline-macro brackets inside a footnote body' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\nText footnote:[x span:requirement[shall not] y.] after.\n"
    )

    footnotes = collect_nodes(core, Ceradoc::CoreModel::FootnoteElement)
    expect(footnotes.size).to eq(1)
    expect(footnotes.first.content).to eq('x shall not y.')
    expect(collect_nodes(footnotes.first, Ceradoc::CoreModel::SpanElement)).not_to be_empty
    paragraph = collect_nodes(core, Ceradoc::CoreModel::ParagraphBlock).first
    expect(paragraph.content).to eq('Text x span:requirement[shall not] y. after.')
  end

  it 'parses named footnotes with keyword words and nested macros in a table cell' do
    core = Ceradoc::AsciiDoc.parse_to_core(<<~ADOC)
      = T

      |===
      | Cell footnote:deprecated_subfilters[The values were deprecated in PDF 2.0.] span:requirement[shall] be used. footnote:deprecated_subfilters[] |
      |===
    ADOC

    footnotes = collect_nodes(core, Ceradoc::CoreModel::FootnoteElement)
    expect(footnotes.size).to eq(2)
    expect(footnotes.map(&:content)).to all(eq('The values were deprecated in PDF 2.0.'))
    expect(footnotes.last.target).to eq('deprecated_subfilters')
  end
end
