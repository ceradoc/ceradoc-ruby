# frozen_string_literal: true

require 'spec_helper'
require 'fileutils'
require 'tmpdir'

RSpec.describe 'Ceradoc::AsciiDoc.parse_with_core' do
  it 'returns equivalent format model and CoreModel from one parse' do
    text = "= Title\n\n== Section\n\nBody text.\n"

    model, core = Ceradoc::AsciiDoc.parse_with_core(text)

    expect(model).to be_a(Ceradoc::AsciiDoc::Model::Document)
    expect(core).to be_a(Ceradoc::CoreModel::DocumentElement)
    expect(JSON.parse(core.to_json)).to eq(
      JSON.parse(Ceradoc::AsciiDoc.parse_to_core(text).to_json)
    )
  end

  it 'parses an included fragment with core and reuses it through parse_cache' do
    Dir.mktmpdir('ceradoc-parse-pair') do |dir|
      File.write(File.join(dir, 'section.adoc'),
                 "== Included Section\n\nIncluded body.\n")
      root = Ceradoc.parse("= Title\n\ninclude::section.adoc[]\n",
                           format: :asciidoc)
      content = File.read(File.join(dir, 'section.adoc'))
      cache = {}

      model, fragment_core = Ceradoc::AsciiDoc.parse_included_with_core(
        content, cache: cache
      )
      expect(model).to be_a(Ceradoc::AsciiDoc::Model::Document)
      expect(fragment_core).to be_a(Ceradoc::CoreModel::DocumentElement)
      expect(cache).not_to be_empty

      cached = Ceradoc.resolve_includes(
        root, base_dir: dir, parse_cache: cache
      )
      plain = Ceradoc.resolve_includes(root, base_dir: dir)
      expect(JSON.parse(cached.to_json)).to eq(JSON.parse(plain.to_json))
    end
  end

  it 'keeps cell-relative source lines when parsing an included fragment' do
    text = "== Section\n\n|===\na| * item one\ncontinuation *bold*\n* item two\n| other\n|===\n"
    _, included_core = Ceradoc::AsciiDoc.parse_included_with_core(text)
    plain_core = Ceradoc::AsciiDoc.parse_to_core(text)
    collect_lines = lambda do |node, out = []|
      case node
      when Hash
        out << node['source_line'] if node.key?('source_line') && node['source_line']
        node.each_value { |value| collect_lines.call(value, out) }
      when Array
        node.each { |value| collect_lines.call(value, out) }
      end
      out
    end

    included_lines = collect_lines.call(JSON.parse(included_core.to_json))
    plain_lines = collect_lines.call(JSON.parse(plain_core.to_json))

    expect(included_lines).to eq(plain_lines)
    root = JSON.parse(included_core.to_json)
    cell = root.dig('children', 0, 'children', 0, 'rows', 0, 'cells', 0)
    cell_list_item_lines = collect_lines.call(cell)
    expect(cell_list_item_lines).to include(1, 2, 3)
  end
end
