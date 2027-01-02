# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'AsciiDoc definition-list inline markup and anchors' do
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
    if node.is_a?(Ceradoc::CoreModel::DefinitionItem)
      node.term_children.each { |child| collect_nodes(child, wanted, out, seen) }
      node.definition_children.each { |child| collect_nodes(child, wanted, out, seen) }
    end
    out
  end

  def roundtrip(source)
    core = Ceradoc::AsciiDoc.parse_to_core("= T\n\n#{source}\n")
    [core, Ceradoc.serialize(core, to: :asciidoc)]
  end

  it 'keeps bold, xref and stem markup in a definition' do
    {
      'Term:: *bold* definition' => 'Term:: *bold* definition',
      'Term:: <<ref>> definition' => 'Term:: <<ref>> definition',
      'Term:: stem:[x] definition' => 'Term:: stem:[x] definition'
    }.each do |source, expected|
      core, output = roundtrip(source)
      item = collect_nodes(core, Ceradoc::CoreModel::DefinitionItem).first
      expect(item.definition_children).not_to be_empty
      expect(output).to include(expected)
      reparsed = Ceradoc::AsciiDoc.parse_to_core(output)
      expect(Ceradoc.serialize(reparsed, to: :asciidoc)).to eq(output)
    end
  end

  it 'keeps a definition item anchor' do
    core, output = roundtrip('[[id1]]Term:: definition')
    item = collect_nodes(core, Ceradoc::CoreModel::DefinitionItem).first
    expect(item.id).to eq('id1')
    expect(output).to include('[[id1]]Term:: definition')
  end

  it 'keeps an inline image in a definition' do
    core, output = roundtrip('html:: image:a.png[200,300]')
    item = collect_nodes(core, Ceradoc::CoreModel::DefinitionItem).first
    images = collect_nodes(item, Ceradoc::CoreModel::Image)
    expect(images.size).to eq(1)
    expect(images.first.src).to eq('a.png')
    expect(output).to include('html:: image:a.png[200,300]')
  end

  it 'keeps a link target and label in a definition' do
    _core, output = roundtrip('identifier:: http://example.com/req[*req/core*]')
    expect(output).to include('identifier:: http://example.com/req[*req/core*]')
  end
end
