# frozen_string_literal: true

require 'spec_helper'

# ceradoc/ceradoc-ruby#731, #732: the RST serializer escapes inline markup
# in the text it re-emits. Markup the parse keeps verbatim (a definition
# term, a line-block line, a paragraph's line endings) must be read back
# unescaped, or the model changes and every serialize pass adds another
# backslash.
RSpec.describe 'RST inline escaping round-trips' do
  def fixed_point(text)
    core1 = Ceradoc.parse(text, format: :rst)
    text1 = Ceradoc.serialize(core1, to: :rst)
    core2 = Ceradoc.parse(text1, format: :rst)
    [core1, text1, core2, Ceradoc.serialize(core2, to: :rst)]
  end

  it 'reads an escaped [ at line start back as a paragraph, not a list' do
    core1, text1, core2, text2 = fixed_point("T\n=\n\nText.\n[cols=\"1,1\"]\n")
    expect(core1.children.map(&:class)).to eq([Ceradoc::CoreModel::ParagraphBlock])
    expect(core1.children.first.content).to eq('Text. [cols="1,1"]')
    expect(core2.children.map(&:class)).to eq([Ceradoc::CoreModel::ParagraphBlock])
    expect(Ceradoc::Diff.compare(core1, core2).changes).to eq([])
    expect(text1).to eq(text2)
  end

  it 'keeps a directive-body definition term unescaped' do
    source = "T\n=\n\n.. note:: Careful\n   :class: warn\n\n[quote]\n   Body.\n"
    core1, text1, core2, = fixed_point(source)
    expect(Ceradoc::Diff.compare(core1, core2).changes).to eq([])
    term = core1.children.last.items.first.terms.first
    expect(term).to eq('[quote]')
    expect(text1).to include('\\[quote]')
  end

  it 'does not compound the escape of a | in a line block' do
    source = "T\n* =\n\na\n\n----\n[source,ruby]\n\nb\n  | a | b |\n"
    core1, text1, core2, text2 = fixed_point(source)
    # The line block sits in the definition of the `b` term: the CoreModel
    # carries a definition's blocks in `definition_children`.
    definition = core1.children
                      .find { |child| child.is_a?(Ceradoc::CoreModel::DefinitionList) }
                      .items.first
    verse = definition.definition_children.find do |child|
      child.is_a?(Ceradoc::CoreModel::VerseBlock)
    end
    expect(verse.content).to eq('a | b |')
    expect(Ceradoc::Diff.compare(core1, core2).changes).to eq([])
    expect(text1).to eq(text2)
    expect(text1).to include('| a \\| b \\|')
    expect(text1).not_to include('\\\\|')
  end

  it 'writes an image directive option that has no typed slot back out' do
    core1, text1, core2, text2 = fixed_point("T\n=\n\n.. image:: a.png\n   :wi—dth: 200px\n")
    image = core1.children.first
    expect(image.element_attributes.map(&:name)).to eq(['wi—dth'])
    expect(text1).to include(':wi—dth: 200px')
    expect(Ceradoc::Diff.compare(core1, core2).changes).to eq([])
    expect(text1).to eq(text2)
  end

  it 'keeps a paragraph content folded the way its inline run is' do
    core = Ceradoc.parse("T\n=\n\nText.\ncontinued\n", format: :rst)
    expect(core.children.first.content).to eq('Text. continued')
  end
end
