# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

RSpec.describe 'Ceradoc::Selagraph include directives' do
  let(:source) { "include \"section.sel\" as scoped\n\nAfter.\n" }

  it 'parses an include with an alias into the Selagraph model' do
    section = Ceradoc::Selagraph.parse(source).blocks.find do |block|
      block.is_a?(Ceradoc::Selagraph::Model::Section)
    end
    children = section ? section.blocks : Ceradoc::Selagraph.parse(source).blocks
    include_node = children.find { |block| block.is_a?(Ceradoc::Selagraph::Model::Include) }
    expect(include_node).to be_a(Ceradoc::Selagraph::Model::Include)
    expect(include_node.target).to eq('section.sel')
    expect(include_node.alias_name).to eq('scoped')
  end

  it 'serializes the include directive round-trip' do
    expect(Ceradoc::Selagraph.serialize(Ceradoc::Selagraph.parse(source)))
      .to eq(source)
  end

  it 'maps the include into the CoreModel and back' do
    core = Ceradoc::Selagraph.parse_to_core(source)
    include_node = core.children.find { |child| child.is_a?(Ceradoc::CoreModel::Include) }
    expect(include_node.target).to eq('section.sel')
    alias_attr = Array(include_node.element_attributes).find { |attr| attr.name == 'as' }
    expect(alias_attr.value).to eq('scoped')

    rebuilt = Ceradoc::Selagraph.serialize(core)
    expect(rebuilt).to include('include "section.sel" as scoped')
  end

  it 'resolves a Selagraph include into the including document' do
    Dir.mktmpdir('selagraph-include') do |dir|
      root = File.join(dir, 'root.sel')
      File.write(root, source)
      File.write(File.join(dir, 'section.sel'), <<~SEL)
        ~~ Scope
        type: iso-standard.section.scope

        This document specifies rice.
      SEL
      core = Ceradoc::Selagraph.parse_to_core(File.read(root))
      resolved = Ceradoc.resolve_includes(core, base_dir: dir, source_path: root)
      section = resolved.children.find do |child|
        child.is_a?(Ceradoc::CoreModel::SectionElement)
      end
      expect(section.title).to eq('Scope')
      expect(section.document_profile).to eq('scope')
      expect(resolved.children).to include(a_kind_of(Ceradoc::CoreModel::ParagraphBlock))
    end
  end
end
