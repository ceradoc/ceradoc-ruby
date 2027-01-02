# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'AsciiDoc delimited block fence length' do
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

  it 'keeps a shorter dash delimiter line inside a longer listing fence and remark' do
    core = Ceradoc::AsciiDoc.parse_to_core(<<~ADOC)
      = T

      [source%unnumbered,subs="+macros"]
      ------------
      SCHEMA geometric_model_schema;
      (* remark
      ----------
      *)
      END_SCHEMA;
      ------------
    ADOC

    blocks = collect_nodes(core, Ceradoc::CoreModel::SourceBlock)
    expect(blocks.size).to eq(1)
    expect(blocks.first.content).to include("(* remark\n----------\n*)")
    expect(blocks.first.content).to include('END_SCHEMA;')
    expect(collect_nodes(core, Ceradoc::CoreModel::ParagraphBlock)).to be_empty
  end

  it 'keeps a longer listing delimiter run as content until the matching fence' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\n------------\nline one\n--------------\nEND_SCHEMA\n"
    )

    block = collect_nodes(core, Ceradoc::CoreModel::SourceBlock).first
    expect(block.content).to include("line one\n--------------\nEND_SCHEMA")
    expect(collect_nodes(core, Ceradoc::CoreModel::ParagraphBlock)).to be_empty
  end

  it 'closes a listing block on a fence matching the opening length' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\n------------\nline one\n------------\nEND_SCHEMA\n"
    )

    block = collect_nodes(core, Ceradoc::CoreModel::SourceBlock).first
    expect(block.content).to eq('line one')
    paragraph = collect_nodes(core, Ceradoc::CoreModel::ParagraphBlock).first
    expect(paragraph.content).to eq('END_SCHEMA')
  end

  it 'keeps a shorter dot delimiter line inside a longer literal fence' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\n............\nline one\n..........\nEND\n............\n"
    )

    block = collect_nodes(core, Ceradoc::CoreModel::LiteralBlock).first
    expect(block.content).to eq("line one\n..........\nEND")
  end

  it 'keeps a longer literal delimiter run as content until the matching fence' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\n....\nline one\n..........\nEND\n"
    )

    block = collect_nodes(core, Ceradoc::CoreModel::LiteralBlock).first
    expect(block.content).to include("line one\n..........\nEND")
    expect(collect_nodes(core, Ceradoc::CoreModel::ParagraphBlock)).to be_empty
  end
end
