# frozen_string_literal: true

require 'spec_helper'

# A verbatim block whose block header carries a style and a language
# (`[source,asciidoc]` on a pass or literal block) parses with the language
# repeated as a positional element attribute. The serializer must restore the
# leading style so reparsing sees the same model instead of a one-positional
# `[asciidoc]` list that loses both the language and the attribute.
RSpec.describe 'verbatim block language style restoration' do
  def block_of(document, klass)
    Array(document.children).find { |child| child.is_a?(klass) }
  end

  it 'serializes a pass block with the style and language positional' do
    source = "[source,asciidoc]\n++++\nRaw content.\n++++\n"
    core = Ceradoc.parse(source, format: :asciidoc)
    pass = block_of(core, Ceradoc::CoreModel::PassBlock)

    expect(pass.language).to eq('asciidoc')
    expect(pass.element_attributes.map { |a| [a.name, a.value] })
      .to include(%w[positional asciidoc])

    output = Ceradoc.serialize(core, to: :asciidoc)
    expect(output).to include("[source,asciidoc]\n++++\nRaw content.\n++++")
  end

  it 'reparses a serialized pass block to the same model' do
    source = "[source,asciidoc]\n++++\nRaw content.\n++++\n"
    core = Ceradoc.parse(source, format: :asciidoc)
    output = Ceradoc.serialize(core, to: :asciidoc)
    reparsed = Ceradoc.parse(output, format: :asciidoc)
    pass = block_of(reparsed, Ceradoc::CoreModel::PassBlock)

    expect(pass.language).to eq('asciidoc')
    expect(pass.element_attributes.map { |a| [a.name, a.value] })
      .to include(%w[positional asciidoc])
    expect(Ceradoc.serialize(reparsed, to: :asciidoc)).to eq(output)
  end

  it 'serializes a literal block with the style and language positional' do
    source = "[source,asciidoc]\n....\nLiteral text.\n....\n"
    core = Ceradoc.parse(source, format: :asciidoc)
    literal = block_of(core, Ceradoc::CoreModel::LiteralBlock)
    output = Ceradoc.serialize(core, to: :asciidoc)
    reparsed = Ceradoc.parse(output, format: :asciidoc)
    reparsed_literal = block_of(reparsed, Ceradoc::CoreModel::LiteralBlock)

    expect(literal.language).to eq('asciidoc')
    expect(output).to include("[source,asciidoc]\n....\nLiteral text.\n....")
    expect(reparsed_literal.language).to eq('asciidoc')
    expect(reparsed_literal.element_attributes.map { |a| [a.name, a.value] })
      .to include(%w[positional asciidoc])
  end

  it 'does not mutate the serialized tree' do
    source = "[source,asciidoc]\n++++\nRaw content.\n++++\n"
    core = Ceradoc.parse(source, format: :asciidoc)
    before = core.to_json

    Ceradoc.serialize(core, to: :asciidoc)

    expect(core.to_json).to eq(before)
  end

  it 'returns the same object when no block needs the style restored' do
    document = Ceradoc::CoreModel::DocumentElement.new(
      children: [Ceradoc::CoreModel::PassBlock.new(content: 'no language')]
    )

    expect(Ceradoc::AsciiDoc::Transform::VerbatimLanguageStyle.apply(document))
      .to equal(document)
  end
end
