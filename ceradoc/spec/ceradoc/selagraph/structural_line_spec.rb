# frozen_string_literal: true

require 'spec_helper'

# ceradoc/ceradoc-ruby#733: a level-1 section is spelled `~ Title`, which the
# grammar must read back as a section, and an unconstrained `__…__` italic
# must be written unconstrained or the adjacent underscore run shifts and
# loses a character per pass.
RSpec.describe 'Selagraph structural-line round-trips' do
  def fixed_point(text)
    core1 = Ceradoc.parse(text, format: :selagraph)
    text1 = Ceradoc.serialize(core1, to: :selagraph)
    core2 = Ceradoc.parse(text1, format: :selagraph)
    [core1, text1, core2, Ceradoc.serialize(core2, to: :selagraph)]
  end

  it 'keeps a level-1 section a section through a re-parse' do
    core1, text1, core2, text2 = fixed_point("= T\n= T\n\none +\ntwo\n")
    expect(core1.title).to eq('T')
    sections = core1.children.grep(Ceradoc::CoreModel::SectionElement)
    expect(sections.map(&:level)).to eq([1])
    expect(sections.first.title).to eq('T')
    expect(core2.children.grep(Ceradoc::CoreModel::SectionElement).map(&:level)).to eq([1])
    expect(Ceradoc::Diff.compare(core1, core2).changes).to eq([])
    expect(text1).to eq(text2)
  end

  it 'keeps the underscore run of an unconstrained italic spelling' do
    source = "= T\n\n[quote]\n____\nQuoted.\n- ____\n"
    core1, text1, core2, text2 = fixed_point(source)
    expect(text1).to eq(source)
    expect(Ceradoc::Diff.compare(core1, core2).changes).to eq([])
    expect(text2).to eq(source)
  end

  it 'still writes a plain italic constrained' do
    text = Ceradoc.serialize(Ceradoc.parse("= T\n\n_plain_\n", format: :selagraph), to: :selagraph)
    expect(text).to include('_plain_')
  end
end
