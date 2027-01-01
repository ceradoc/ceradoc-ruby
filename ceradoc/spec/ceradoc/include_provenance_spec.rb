# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'pathname'
require 'json'

RSpec.describe 'include trusted roots and provenance', :asciidoc do
  def write(dir, mapping)
    mapping.each do |rel, content|
      target = dir.join(rel)
      target.dirname.mkpath
      target.write(content)
    end
  end

  def body_text(core)
    hash = JSON.parse(Ceradoc.serialize(core, to: :mirror_json))
    texts = []
    walker = lambda do |node|
      texts << node['text'] if node['type'] == 'text'
      Array(node['content']).each { |child| walker.call(child) }
    end
    walker.call(hash)
    texts.join
  end

  describe 'trusted roots' do
    it 'allows a path inside a trusted root outside the current base_dir' do
      Dir.mktmpdir('ceradoc-trusted-roots-') do |tmp|
        dir = Pathname.new(tmp)
        write(dir,
              'project/sections/main.adoc' => "include::../templates/part.adoc[]\n",
              'project/templates/part.adoc' => "Trusted content.\n")

        core = Ceradoc.parse(dir.join('project/sections/main.adoc').read, format: :asciidoc)
        diagnostics = []
        flat = Ceradoc.resolve_includes(
          core, base_dir: dir.join('project/sections').to_s,
                trusted_roots: [dir.join('project').to_s],
                source_path: dir.join('project/sections/main.adoc').to_s,
                diagnostics: diagnostics
        )

        expect(body_text(flat)).to include('Trusted content.')
        expect(diagnostics).to be_empty
      end
    end

    it 'rejects a path escaping the trusted roots with an INC005 diagnostic' do
      Dir.mktmpdir('ceradoc-trusted-roots-escape-') do |tmp|
        dir = Pathname.new(tmp)
        write(dir,
              'project/sections/main.adoc' => "include::../../outside.adoc[]\n",
              'outside.adoc' => "Outside content.\n")

        core = Ceradoc.parse(dir.join('project/sections/main.adoc').read, format: :asciidoc)
        diagnostics = []
        expect do
          Ceradoc.resolve_includes(
            core, base_dir: dir.join('project/sections').to_s,
                  trusted_roots: [dir.join('project').to_s],
                  source_path: dir.join('project/sections/main.adoc').to_s,
                  diagnostics: diagnostics
          )
        end.to raise_error(Ceradoc::UnsafeIncludeError)

        diagnostic = diagnostics.find { |d| d.code == 'INC005' }
        expect(diagnostic).not_to be_nil
        expect(diagnostic.anchor).to eq(dir.join('project/sections/main.adoc').to_s)
        expect(diagnostic.line).to eq(1)
        expect(diagnostic.message).to include('outside the trusted roots')
      end
    end
  end

  describe 'provenance edges' do
    it 'records file, target, resolved path, line and depth for nested includes' do
      Dir.mktmpdir('ceradoc-provenance-') do |tmp|
        dir = Pathname.new(tmp)
        write(dir,
              'main.adoc' => "Before.\n\ninclude::sections/part.adoc[]\n",
              'sections/part.adoc' => "include::detail.adoc[]\n",
              'sections/detail.adoc' => "Detail body.\n")

        core = Ceradoc.parse(dir.join('main.adoc').read, format: :asciidoc)
        provenance = []
        flat = Ceradoc.resolve_includes(
          core, base_dir: dir.to_s,
                source_path: dir.join('main.adoc').to_s,
                provenance: provenance
        )

        expect(body_text(flat)).to include('Detail body.')
        expect(provenance.map { |e| [e.target, e.resolved_path, e.line, e.depth] }).to eq(
          [
            ['sections/part.adoc', dir.join('sections/part.adoc').to_s, 3, 0],
            ['detail.adoc', dir.join('sections/detail.adoc').to_s, 1, 1]
          ]
        )
        expect(provenance.first.source).to eq(dir.join('main.adoc').to_s)
        expect(provenance.last.source).to eq(dir.join('sections/part.adoc').to_s)
        expect(provenance.first.format).to eq('asciidoc')
      end
    end
  end
end
