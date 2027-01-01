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
end
