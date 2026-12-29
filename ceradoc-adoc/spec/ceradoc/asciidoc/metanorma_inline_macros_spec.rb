# frozen_string_literal: true

require 'spec_helper'

# ceradoc/ceradoc-ruby#754: the Metanorma inline macros (`span:`, `term:`,
# `index:`, `alt:`/`admitted:`/`deprecated:`/`domain:`/`preferred:`, `lang:`,
# `autonumber:`) become typed CoreModel inline elements instead of staying
# literal text in the paragraph run.
RSpec.describe 'Metanorma inline macros in AsciiDoc CoreModel (#754)' do
  def parse(text)
    Ceradoc::AsciiDoc.parse_to_core(text)
  end

  def paragraph_children(text)
    core = parse(text)
    paragraph = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::ParagraphBlock) }
    paragraph.children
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

  let(:repro) do
    "= T\n\nA span:requirement[shall] B term:UCS[X] C index:foo[C] " \
      'D alt:foo[A] E deprecated:bar[D] F domain:baz[Z] G preferred:foo[P] ' \
      "H lang:en[Hello] I autonumber:note[C] end.\n"
  end

  it 'reads every Metanorma inline macro in the repro into an inline element' do
    children = paragraph_children(repro)
    elements = children.reject { |c| c.is_a?(Ceradoc::CoreModel::TextContent) }
    expect(elements.size).to eq(9)

    span = elements[0]
    expect(span).to be_a(Ceradoc::CoreModel::SpanElement)
    expect(span.content).to eq('shall')
    expect(span.element_attributes.map { |a| [a.name, a.value] })
      .to eq([%w[class requirement]])

    term = elements[1]
    expect(term).to be_a(Ceradoc::CoreModel::TermElement)
    expect(term.format_type).to eq('term')
    expect(term.content).to eq('UCS,X')

    index = elements[2]
    expect(index).to be_a(Ceradoc::CoreModel::InlineElement)
    expect(index.resolve_format_type).to eq('index')
    expect(index.target).to eq('foo')
    expect(index.content).to eq('C')

    designations = elements[3..6]
    expect(designations.map(&:format_type)).to eq(%w[alt deprecated domain preferred])
    expect(designations.map(&:content)).to eq(%w[A D Z P])
    expect(designations.map(&:target)).to eq(%w[foo bar baz foo])

    lang = elements[7]
    expect(lang.resolve_format_type).to eq('lang')
    expect(lang.target).to eq('en')
    expect(lang.content).to eq('Hello')

    autonumber = elements[8]
    expect(autonumber.resolve_format_type).to eq('autonumber')
    expect(autonumber.target).to eq('note')
    expect(autonumber.content).to eq('C')

    paragraph = parse(repro).children[1]
    %w[span:requirement term:UCS index:foo alt:foo deprecated:bar domain:baz
       preferred:foo lang:en autonumber:note].each do |literal|
      expect(paragraph.content).not_to include(literal)
    end
  end

  it 'carries a comma-separated class list on the span element' do
    span = paragraph_children("= T\n\nA span:class1,class2[text] B\n")
           .find { |c| c.is_a?(Ceradoc::CoreModel::SpanElement) }
    expect(span.content).to eq('text')
    expect(span.element_attributes.map { |a| [a.name, a.value] })
      .to eq([['class', 'class1,class2']])
  end

  it 'parses inline markup nested in span, index and lang macro text' do
    span = paragraph_children("= T\n\nA span:title[_Work_] B\n")
           .find { |c| c.is_a?(Ceradoc::CoreModel::SpanElement) }
    expect(span.children.map(&:class)).to include(Ceradoc::CoreModel::ItalicElement)

    index = paragraph_children("= T\n\nA index:see[D,_E_,F] B\n")
            .find do |c|
              c.is_a?(Ceradoc::CoreModel::InlineElement) &&
                c.resolve_format_type == 'index'
            end
    expect(index.target).to eq('see')
    expect(index.content).to eq('D,_E_,F')
    expect(index.children.map(&:class)).to include(Ceradoc::CoreModel::ItalicElement)

    lang = paragraph_children("= T\n\nA lang:fr[_What_] B\n")
           .find do |c|
             c.is_a?(Ceradoc::CoreModel::InlineElement) &&
               c.resolve_format_type == 'lang'
           end
    expect(lang.target).to eq('fr')
    expect(lang.children.map(&:class)).to include(Ceradoc::CoreModel::ItalicElement)
  end

  it 'reads the short designation forms, including preferred and admitted' do
    children = paragraph_children(
      "= T\n\nA preferred:[Term1] admitted:[Term2] alt:[Term3] " \
      "deprecated:[Term4] domain:[Term5] B\n"
    )
    designations = children.select { |c| c.is_a?(Ceradoc::CoreModel::TermElement) }
    expect(designations.map(&:format_type))
      .to eq(%w[preferred admitted alt deprecated domain])
    expect(designations.map(&:content)).to eq(%w[Term1 Term2 Term3 Term4 Term5])
  end

  it 'round-trips the macro repro through both serializer lanes' do
    core, text = expect_round_trip(repro)
    expect(text).to include('span:requirement[shall]')
    expect(text).to include('term:[UCS,X]')
    expect(text).to include('index:foo[C]')
    expect(text).to include('alt:foo[A]')
    expect(text).to include('deprecated:bar[D]')
    expect(text).to include('domain:baz[Z]')
    expect(text).to include('preferred:foo[P]')
    expect(text).to include('lang:en[Hello]')
    expect(text).to include('autonumber:note[C]')
    expect(core).to be_a(Ceradoc::CoreModel::DocumentElement)
  end

  it 'leaves words that merely share a macro prefix as text' do
    children = paragraph_children(
      "= T\n\nspanning terminal indexing alternatives language numbering\n"
    )
    expect(children.size).to eq(1)
    expect(children.first).to be_a(Ceradoc::CoreModel::TextContent)
  end
end
