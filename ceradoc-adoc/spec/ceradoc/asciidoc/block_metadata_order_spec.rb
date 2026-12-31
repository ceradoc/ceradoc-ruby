# frozen_string_literal: true

require 'spec_helper'

# Asciidoctor reads the block header lines (attribute lists and the block
# title) in any order. An attribute list before the title followed by a
# second one after it must stay a single block header: the parser must not
# leave the leading `[` unparsed and fold the title line into the preceding
# paragraph.
RSpec.describe 'block attribute lists around a block title' do
  let(:source) do
    <<~ADOC
      == Section

      Preceding paragraph.

      [.hoverable]
      .The author conjuring some Metanorma magic
      [link="/assets/blog/2018-12-05.png"]
      image::/assets/blog/2018-12-05-c.png[Metanorma magic]

      Following paragraph.
    ADOC
  end
  let(:core) { Ceradoc.parse(source, format: :asciidoc) }
  let(:section) { core.children.find { |child| child.is_a?(Ceradoc::CoreModel::SectionElement) } }
  let(:image) { section.children.find { |child| child.is_a?(Ceradoc::CoreModel::Image) } }

  it 'keeps the leading parser from folding metadata into the preceding paragraph' do
    expect(section.children.first).to be_a(Ceradoc::CoreModel::ParagraphBlock)
    expect(section.children.first.content).to eq('Preceding paragraph.')
  end

  it 'attaches the title and attributes to the image block' do
    expect(image.title).to eq('The author conjuring some Metanorma magic')
    expect(image.alt).to eq('Metanorma magic')
    expect(section.children.last).to be_a(Ceradoc::CoreModel::ParagraphBlock)
    expect(section.children.last.content).to eq('Following paragraph.')
  end

  it 'round-trips the section as a fixed point' do
    output = Ceradoc.serialize(core, to: :asciidoc)
    reparsed = Ceradoc.parse(output, format: :asciidoc)
    reparsed_section = reparsed.children.find { |child| child.is_a?(Ceradoc::CoreModel::SectionElement) }

    expect(reparsed_section.children.map(&:class)).to eq(section.children.map(&:class))
    expect(Ceradoc.serialize(reparsed, to: :asciidoc)).to eq(output)
  end
end
