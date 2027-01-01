# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'pathname'

RSpec.describe Ceradoc::ParseCache do
  it 'serves repeated parses from the content-addressed cache with stats' do
    cache = described_class.new
    text = "# Title\n\nBody text.\n"

    first = cache.parse(text, format: :markdown)
    second = cache.parse(text, format: :markdown)

    expect(second).to equal(first)
    expect(cache.hits).to eq(1)
    expect(cache.misses).to eq(1)
    expect(cache.size).to eq(1)
    expect(cache.stats.hits).to eq(1)
    expect(cache.stats.misses).to eq(1)
    expect(cache.stats.size).to eq(1)
    expect(cache.stats.parse_seconds).to be >= 0
    expect(cache.stats.to_s).to match(/\Ahits=1 misses=1 size=1 parse_seconds=\d+\.\d{4}\z/)
  end

  it 'treats different content or formats as distinct entries' do
    cache = described_class.new

    cache.parse("# One\n", format: :markdown)
    cache.parse("# Two\n", format: :markdown)
    cache.parse("= One\n", format: :asciidoc)

    expect(cache.misses).to eq(3)
    expect(cache.size).to eq(3)
    expect(cache.hits).to eq(0)
  end

  it 'reports hits when resolve_includes reads a pre-populated ParseCache' do
    Dir.mktmpdir('ceradoc-parse-cache-') do |tmp|
      dir = Pathname.new(tmp)
      dir.join('section.adoc').write("== Included Section\n\nIncluded body.\n")
      root = Ceradoc.parse("= Title\n\ninclude::section.adoc[]\n", format: :asciidoc)
      content = dir.join('section.adoc').read
      cache = described_class.new
      Ceradoc::AsciiDoc.parse_included_with_core(content, cache: cache)

      resolved = Ceradoc.resolve_includes(root, base_dir: dir.to_s, parse_cache: cache)

      expect(resolved).to be_a(Ceradoc::CoreModel::DocumentElement)
      expect(cache.hits).to eq(1)
      expect(cache.misses).to eq(0)
    end
  end

  it 'parses and stores a missing include on a ParseCache miss' do
    Dir.mktmpdir('ceradoc-parse-cache-miss-') do |tmp|
      dir = Pathname.new(tmp)
      dir.join('section.adoc').write("Included body.\n")
      root = Ceradoc.parse("= Title\n\ninclude::section.adoc[]\n", format: :asciidoc)
      cache = described_class.new

      resolved = Ceradoc.resolve_includes(root, base_dir: dir.to_s, parse_cache: cache)

      expect(resolved).to be_a(Ceradoc::CoreModel::DocumentElement)
      expect(cache.misses).to eq(1)
      expect(cache.size).to eq(1)
      expect(cache.stats.parse_seconds).to be >= 0
    end
  end
end
