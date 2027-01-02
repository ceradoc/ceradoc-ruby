# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'AsciiDoc table cell and heading parsing' do
  def find_table(node, seen = {}.compare_by_identity)
    return nil unless node.is_a?(Ceradoc::CoreModel::Base)
    return nil if seen[node]

    seen[node] = true
    return node if node.is_a?(Ceradoc::CoreModel::Table)

    node.class.attributes.each_key do |name|
      value = node.public_send(name)
      Array(value).each do |child|
        found = find_table(child, seen)
        return found if found
      end
    end
    nil
  end

  it 'parses colspan and rowspan from a table cell format spec' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\n[cols=\"5*\"]\n|===\n3.2+a| Span cell | B | C\n|===\n"
    )
    cell = find_table(core).rows[0].cells[0]

    expect(cell.colspan).to eq(3)
    expect(cell.rowspan).to eq(2)
  end

  it 'parses a colspan that is not followed by a rowspan' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\n[cols=\"16*\"]\n|===\n16+a| Wide cell\n|===\n"
    )
    cell = find_table(core).rows[0].cells[0]

    expect(cell.colspan).to eq(16)
    expect(cell.rowspan).to be_nil
  end

  it 'keeps an equals-prefixed table cell as text' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\n|===\n|=TCM2_RC_VALUE|—\n|===\n"
    )
    cell = find_table(core).rows[0].cells[0]

    expect(cell.content).to eq('=TCM2_RC_VALUE')
    expect(cell.children).to all(be_a(Ceradoc::CoreModel::TextContent))
    expect(cell.children.map(&:text)).to eq(['=TCM2_RC_VALUE'])
  end

  it 'does not treat an equals-prefixed line without a space as a heading' do
    core = Ceradoc::AsciiDoc.parse_to_core("=TCM2_RC_VALUE\n")

    expect(core.children.grep(Ceradoc::CoreModel::HeaderElement)).to be_empty
    paragraph = core.children.find do |child|
      child.is_a?(Ceradoc::CoreModel::ParagraphBlock)
    end
    expect(paragraph).not_to be_nil
    expect(paragraph.content).to eq('=TCM2_RC_VALUE')
  end

  def find_node(node, klass, seen = {}.compare_by_identity)
    return nil unless node.is_a?(Ceradoc::CoreModel::Base)
    return nil if seen[node]

    seen[node] = true
    return node if node.is_a?(klass)

    node.class.attributes.each_key do |name|
      Array(node.public_send(name)).each do |child|
        found = find_node(child, klass, seen)
        return found if found
      end
    end
    nil
  end

  it 'parses cross-line italic emphasis in an a| table cell' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\n|===\na| first\n_emph\nacross_\n|===\n"
    )
    cell = find_node(core, Ceradoc::CoreModel::TableCell)
    italic = find_node(cell, Ceradoc::CoreModel::ItalicElement)

    expect(italic).not_to be_nil
    expect(italic.content).to eq("emph\nacross")
  end

  it 'keeps cross-line hard breaks and emphasis in an a| table cell' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\n|===\na| first +\n_emph\nacross_\n|===\n"
    )
    cell = find_node(core, Ceradoc::CoreModel::TableCell)

    expect(find_node(cell, Ceradoc::CoreModel::HardLineBreakElement)).not_to be_nil
    italic = find_node(cell, Ceradoc::CoreModel::ItalicElement)
    expect(italic).not_to be_nil
    expect(italic.content).to eq("emph\nacross")
  end
end
