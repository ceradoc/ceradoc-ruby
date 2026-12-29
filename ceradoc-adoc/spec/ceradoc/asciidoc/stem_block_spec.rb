# frozen_string_literal: true

require 'spec_helper'

# ceradoc/ceradoc-ruby#755: `[stem]` blocks take their notation from the
# block style or the document `:stem:` attribute (default AsciiMath), and
# `[stem%unnumbered]` stays a StemBlock keeping its style and option.
RSpec.describe 'AsciiDoc [stem] blocks (#755)' do
  def parse(text)
    Ceradoc::AsciiDoc.parse_to_core(text)
  end

  def stem_block(core)
    core.children.find { |c| c.is_a?(Ceradoc::CoreModel::StemBlock) }
  end

  def ruby_lane(core)
    adoc = Ceradoc::AsciiDoc::Transform::FromCoreModel.transform(core)
    Ceradoc::AsciiDoc::Serializer.serialize(adoc)
  end

  def engine_lane(core)
    return nil unless Ceradoc::Native.available?

    Ceradoc::AsciiDoc.native_serialize_document(core, {})
  end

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

  it 'takes the [stem] notation from the :stem: document attribute' do
    ['', ':stem: asciimath', ':stem: latexmath'].each do |notation|
      src = +"= T\n"
      src << "#{notation}\n" unless notation.empty?
      src << "\n[stem]\n++++\nx = 1\n++++\n"
      stem = stem_block(parse(src))
      expected = notation == ':stem: latexmath' ? 'latex' : 'asciimath'
      expect(stem).to be_a(Ceradoc::CoreModel::StemBlock)
      expect(stem.language).to eq(expected), "notation #{notation.inspect}"
    end
  end

  it 'honours the block style and the explicit positional notation' do
    {
      '[stem,latexmath]' => 'latex',
      '[stem,asciimath]' => 'asciimath',
      '[asciimath]' => 'asciimath',
      '[latexmath]' => 'latex'
    }.each do |style, expected|
      core = parse("= T\n\n#{style}\n++++\nx = 1\n++++\n")
      expect(stem_block(core).language).to eq(expected), style
    end
  end

  it 'reads [stem%unnumbered] as a StemBlock keeping the style and option' do
    src = "= T\n:stem: asciimath\n\n[stem%unnumbered]\n++++\ny = 2\n++++\n"
    core = parse(src)
    stem = stem_block(core)
    expect(stem).to be_a(Ceradoc::CoreModel::StemBlock)
    expect(stem.language).to eq('asciimath')
    expect(stem.block_semantic_type).to be_nil
    expect(stem.element_attributes.map { |a| [a.name, a.value] })
      .to eq([%w[option unnumbered]])

    _core, text = expect_round_trip(src)
    expect(text).to include('[asciimath%unnumbered]')
  end

  it 'round-trips [stem%unnumbered] with a latexmath document attribute' do
    src = "= T\n:stem: latexmath\n\n[stem%unnumbered]\n++++\ny = 2\n++++\n"
    stem = stem_block(parse(src))
    expect(stem.language).to eq('latex')
    expect(stem.element_attributes.map { |a| [a.name, a.value] })
      .to eq([%w[option unnumbered]])

    _core, text = expect_round_trip(src)
    expect(text).to include('[stem%unnumbered,latexmath]')
  end

  it 'round-trips [stem,latexmath] and plain [stem] blocks' do
    expect_round_trip("= T\n\n[stem,latexmath]\n++++\nx = 1\n++++\n")
    expect_round_trip("= T\n\n[stem]\n++++\nx = 1\n++++\n")
    expect_round_trip("= T\n:stem: latexmath\n\n[stem]\n++++\nx = 1\n++++\n")
  end

  it 'keeps plain ++++ passthrough blocks as PassBlock' do
    core = parse("= T\n\n++++\n<b>raw</b>\n++++\n")
    block = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::PassBlock) }
    expect(block).to be_a(Ceradoc::CoreModel::PassBlock)
    expect(block.content).to eq('<b>raw</b>')
  end
end
