# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'AsciiDoc multiline table cell inline parsing' do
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

  it 'parses nested bold and span markup inside emphasis in a multiline a| cell' do
    core = Ceradoc::AsciiDoc.parse_to_core(<<~ADOC)
      = T

      [cols="1a"]
      |===
      a| (_Optional; meaningful only if *Cap* is span:pdf-keyword[true]; PDF 1.7_) An array that span:requirement[shall] be used.

      Default value: `[ 0.0 0.0 ]`.
      |===
    ADOC

    cell = collect_nodes(core, Ceradoc::CoreModel::TableCell).first
    italic = collect_nodes(cell, Ceradoc::CoreModel::ItalicElement).first
    expect(italic.content).to eq(
      'Optional; meaningful only if *Cap* is span:pdf-keyword[true]; PDF 1.7'
    )
    expect(collect_nodes(italic, Ceradoc::CoreModel::BoldElement).map(&:content)).to eq(['Cap'])
    expect(collect_nodes(italic, Ceradoc::CoreModel::SpanElement).map(&:content)).to eq(['true'])
    expect(collect_nodes(cell, Ceradoc::CoreModel::SpanElement).map(&:content)).to include('shall')

    texts = cell.children.grep(Ceradoc::CoreModel::TextContent).map(&:text)
    expect(texts).to include(a_string_including('be used. Default value:'))
    expect(texts).to all(satisfy { |text| !text.include?("\n") })
  end

  it 'keeps constrained bold adjacent to the italic delimiter literal' do
    ['_*foo* bar_', '_bar *foo*_', '_x *foo*_', '_*(Note: OCEAN CHARTS ...)*_'].each do |source|
      core = Ceradoc::AsciiDoc.parse_to_core("= T\n\n#{source}\n")
      italic = collect_nodes(core, Ceradoc::CoreModel::ItalicElement).first
      expect(collect_nodes(italic, Ceradoc::CoreModel::BoldElement)).to be_empty, source
    end

    nested = Ceradoc::AsciiDoc.parse_to_core("= T\n\n_x *y* z_\n")
    italic = collect_nodes(nested, Ceradoc::CoreModel::ItalicElement).first
    expect(collect_nodes(italic, Ceradoc::CoreModel::BoldElement).map(&:content)).to eq(['y'])

    mixed = Ceradoc::AsciiDoc.parse_to_core("= T\n\n_*foo* x *bar* y_\n")
    italic = collect_nodes(mixed, Ceradoc::CoreModel::ItalicElement).first
    expect(collect_nodes(italic, Ceradoc::CoreModel::BoldElement).map(&:content)).to eq(['bar'])
  end

  it 'keeps a hard-break continuation line as paragraph text in a multiline cell' do
    core = Ceradoc::AsciiDoc.parse_to_core(<<~ADOC)
      = T

      [cols="4*"]
      |===
      4+| NOTES: 1. \\* The scale bands may be varied to suit regional needs. +
      2. The blocks of numbers listed above include numbers already in use. +
      3. In the event of 4 digits not providing sufficient INT numbers for a region, a
      5th digit may be added at the unit end of the existing allocated 4 digit numbers.
      Alphabetical prefixes or suffixes should not be used.
      |===
    ADOC

    cell = collect_nodes(core, Ceradoc::CoreModel::TableCell).first
    expect(collect_nodes(cell, Ceradoc::CoreModel::ListBlock)).to be_empty
    expect(cell.children.grep(Ceradoc::CoreModel::HardLineBreakElement).size).to eq(2)
    last = cell.children.last
    expect(last).to be_a(Ceradoc::CoreModel::TextContent)
    expect(last.text).to start_with('3. In the event of 4 digits')
    expect(last.text).to include(' a 5th digit may be added')
    expect(last.text).not_to include("\n")
  end
end
