# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'fileutils'
require 'digest'

# Conversion cache (#763): a content-addressed result store keyed by the
# input bytes, formats, normalized options, Ceradoc version and the
# sealed grammar artifact checksums of the formats involved; entries are
# written atomically at DIR/<2 hex>/<digest>.json.
RSpec.describe Ceradoc::Cache do
  let(:dir) { Dir.mktmpdir('ceradoc_cache_spec') }
  let(:cache) { described_class.new(dir) }
  let(:text) { "# Title\n\nBody *text*.\n" }
  let(:key) { described_class.key(input: text, from: :markdown, to: :html) }

  after { FileUtils.remove_entry(dir) if File.directory?(dir) }

  describe '.key' do
    def key_for(**overrides)
      described_class.key(input: text, from: :markdown, to: :html, **overrides)
    end

    it 'is a stable 64-hex SHA-256 digest for the same inputs' do
      expect(key).to match(/\A[0-9a-f]{64}\z/)
      expect(key_for).to eq(key)
    end

    it 'changes when the input bytes change' do
      expect(key_for(input: "# Title\n\nBody *other*.\n")).not_to eq(key)
    end

    it 'changes when the source format changes' do
      expect(key_for(from: :asciidoc)).not_to eq(key)
    end

    it 'changes when the target format changes' do
      expect(key_for(to: :asciidoc)).not_to eq(key)
    end

    it 'normalizes format aliases to the canonical format' do
      expect(key_for(from: :md)).to eq(key)
      expect(key_for(from: :adoc)).to eq(key_for(from: :asciidoc))
    end

    it 'changes when a conversion option changes' do
      expect(key_for(options: { toc: true })).not_to eq(key)
      expect(key_for(options: { lang: 'fr' })).not_to eq(key)
    end

    it 'is stable under option order and symbol/string spelling' do
      first = key_for(options: { toc: true, theme: :modern, lang: 'en' })
      second = key_for(options: { 'lang' => 'en', 'theme' => 'modern', 'toc' => true })

      expect(first).to eq(second)
    end

    it 'normalizes nested conversion options' do
      first = key_for(options: { nested: { b: 1, a: :x } })
      second = key_for(options: { 'nested' => { 'a' => 'x', 'b' => 1 } })

      expect(first).to eq(second)
    end

    it 'changes when the Ceradoc version changes' do
      expect(key_for(version: '0.0.1')).not_to eq(key)
    end

    it 'changes when the sealed artifact checksum changes' do
      first = key_for(artifacts: { markdown: 'a' * 64 })
      second = key_for(artifacts: { markdown: 'b' * 64 })

      expect(first).not_to eq(second)
      expect(first).not_to eq(key)
    end

    it 'includes the sealed artifact checksum of the formats involved' do
      sums = described_class::Artifacts.checksums(:markdown, :html)
      artifact = Ceradoc::Markdown::Parser::Grammar::ARTIFACT_PATH

      expect(sums.keys).to eq(['markdown'])
      expect(sums['markdown']).to eq(Digest::SHA256.file(artifact).hexdigest)
      expect(key_for(artifacts: sums)).to eq(key)
    end

    it 'does not include artifacts of formats that are not involved' do
      expect(described_class::Artifacts.checksums(:html)).to be_empty
    end
  end

  describe '#fetch, #lookup, #store' do
    it 'computes, stores and returns on a miss, and serves a hit without yielding' do
      computed = cache.fetch(key, from: :markdown, to: :html) do
        Ceradoc.convert(text, from: :markdown, to: :html)
      end
      yielded = false
      cached = cache.fetch(key, from: :markdown, to: :html) do
        yielded = true
        'other'
      end

      expect(cached).to eq(computed)
      expect(yielded).to be(false)
      expect(cache.stats.hits).to eq(1)
      expect(cache.stats.misses).to eq(1)
      expect(cache.stats.size).to eq(1)
    end

    it 'stores an entry at DIR/<2 hex>/<digest>.json with metadata' do
      cache.store(key, '<h1>Title</h1>', from: :markdown, to: :html)
      path = File.join(dir, key[0, 2], "#{key}.json")

      expect(File.exist?(path)).to be(true)
      entry = described_class::Entry.from_json(File.read(path))
      expect(entry.key).to eq(key)
      expect(entry.source_format).to eq('markdown')
      expect(entry.target_format).to eq('html')
      expect(entry.content).to eq('<h1>Title</h1>')
      expect(entry.created).to match(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\z/)
    end

    it 'writes atomically, leaving no temp files behind' do
      cache.store(key, 'value')

      expect(Dir.children(File.join(dir, key[0, 2]))).to eq(["#{key}.json"])
    end

    it 'treats a corrupt entry as a miss and recomputes' do
      cache.store(key, 'old')
      File.write(File.join(dir, key[0, 2], "#{key}.json"), '{not json')

      expect(cache.lookup(key)).to be_nil
      expect(cache.fetch(key) { "new #{text}" }).to eq("new #{text}")
      expect(cache.lookup(key)).to eq("new #{text}")
    end

    it 'returns the cached text byte for byte' do
      output = Ceradoc.convert(text, from: :markdown, to: :html)
      cache.store(key, output)

      expect(cache.lookup(key)).to eq(output)
      expect(cache.lookup(key).b).to eq(output.b)
    end

    it 'reports stats as a one-line summary' do
      cache.fetch(key) { text.dup }
      cache.lookup(key)

      expect(cache.stats.to_s).to eq('hits=1 misses=1 size=1')
    end

    it 'rejects a key that is not a SHA-256 hex digest' do
      expect { cache.lookup('../../etc/passwd') }
        .to raise_error(ArgumentError, /invalid cache key/)
    end

    it 'requires a cache directory' do
      expect { described_class.new(nil) }.to raise_error(ArgumentError, /cache directory/)
    end
  end

  describe '#clear' do
    it 'removes every entry, resets the counters and prunes empty prefix dirs' do
      cache.fetch(key) { text.dup }
      other = described_class.key(input: text, from: :markdown, to: :asciidoc)
      cache.fetch(other) { "#{text} other" }

      expect(cache.size).to eq(2)
      expect(cache.clear).to eq(2)
      expect(cache.size).to eq(0)
      expect(cache.lookup(key)).to be_nil
      expect(Dir.children(dir)).to be_empty
      expect(cache.stats.hits).to eq(0)
      expect(cache.stats.misses).to eq(1)
    end
  end
end
