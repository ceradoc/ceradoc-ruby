# frozen_string_literal: true

require 'spec_helper'
require 'json'

RSpec.describe Ceradoc::Conventions do
  after { described_class.reset! }

  # Ractor#value arrived in Ruby 4.0; earlier Ruby exposes #take.
  def ractor_value(ractor)
    if Gem::Version.new(RUBY_VERSION) >= Gem::Version.new('4.0')
      ractor.value
    else
      ractor.take
    end
  end

  describe 'built-in defaults' do
    it 'publishes a frozen shared default registry' do
      registry = described_class.default_registry

      expect(registry).to be_frozen
      expect(described_class::Defaults::TABLES).to be_frozen
      expect(Ractor.shareable?(registry)).to be(true)
    end

    it 'lists the built-in input formats' do
      expect(described_class.formats).to include(
        :asciidoc, :markdown, :html, :latex, :rst, :selagraph, :cham,
        :mirror_json, :mirror_yaml
      )
    end

    it 'constructs a standalone registry from the built-in tables' do
      registry = Ceradoc::Conventions::Registry.new

      expect(registry.fetch(:asciidoc, :admonition_styles)).to include('note')
      expect(registry.layers).to eq([:default])
    end

    it 'provides AsciiDoc admonition styles and block delimiters' do
      styles = described_class.fetch(:asciidoc, :admonition_styles)
      delimiters = described_class.fetch(:asciidoc, :block_delimiters)

      expect(styles).to include('note', 'tip', 'warning', 'caution', 'important')
      expect(styles).to be_frozen
      expect(delimiters['-']).to eq(:source_code)
      expect(delimiters).to be_frozen
      expect(described_class.origin(:asciidoc, :admonition_styles)).to eq(:default)
    end

    it 'provides Markdown admonition styles, flavors and prefixes' do
      expect(described_class.fetch(:markdown, :admonition_styles))
        .to eq(%w[note tip warning important caution])
      expect(described_class.fetch(:markdown, :flavors)).to include('gfm')
      expect(described_class.fetch(:markdown, :paragraph_prefixes)[:blockquote])
        .to eq('> ')
    end

    it 'matches values case-insensitively' do
      expect(described_class.known?(:asciidoc, :admonition_styles, 'NOTE')).to be(true)
      expect(described_class.known?(:asciidoc, :admonition_styles, 'danger')).to be(false)
    end

    it 'returns the whole convention table for a format' do
      table = described_class.table(:asciidoc)

      expect(table).to include(:admonition_styles, :macros, :block_delimiters)
      expect(table).to be_frozen
    end

    it 'returns nil for unknown formats and kinds' do
      expect(described_class.fetch(:nosuchformat, :macros)).to be_nil
      expect(described_class.fetch(:asciidoc, :nosuchkind)).to be_nil
    end

    it 'is the single source for the AsciiDoc admonition and delimiter tables' do
      styles = Ceradoc::AsciiDoc::Transform::ElementTransformers::AdmonitionStyles
      delimiters = Ceradoc::AsciiDoc::DelimiterMapping

      expect(styles::BUILTIN)
        .to eq(described_class.default_registry.fetch(:asciidoc, :admonition_styles))
      expect(delimiters::CHAR_TO_SEMANTIC)
        .to eq(described_class.default_registry.fetch(:asciidoc, :block_delimiters))
      expect(Ceradoc::Markdown::Behaviors::Admonition::ALLOWED_TYPES)
        .to eq(described_class.default_registry.fetch(:markdown, :admonition_styles))
      expect(Ceradoc::Html::TagMapping::ELEMENT_TO_TAG)
        .to eq(described_class.default_registry.fetch(:html, :tags))
      expect(Ceradoc::Latex::Parser::SECTION_LEVELS)
        .to eq(described_class.default_registry.fetch(:latex, :section_commands))
      expect(Ceradoc::Rst::Model::ADORNMENTS)
        .to eq(described_class.default_registry.fetch(:rst, :adornments))
      expect(Ceradoc::Rst::Parser::CODE_DIRECTIVES)
        .to eq(described_class.default_registry.fetch(:rst, :code_directives))
    end

    it 'keeps the AsciiDoc admonition style registry working' do
      styles = Ceradoc::AsciiDoc::Transform::ElementTransformers::AdmonitionStyles
      styles.register('DANGER')

      expect(styles.admonition?('danger')).to be(true)
      expect(styles.canonicalize('danger')).to eq('DANGER')
      expect(styles.all_styles).to include('danger')
      expect(styles.custom).to eq(['danger'])
    end

    it 'keeps AsciiDoc admonition extensions per Ractor' do
      styles = Ceradoc::AsciiDoc::Transform::ElementTransformers::AdmonitionStyles
      result = ractor_value(Ractor.new(styles) do |admonition_styles|
        admonition_styles.register('ractor_probe')
        [admonition_styles.admonition?('RACTOR_PROBE'),
         admonition_styles.custom].join('/')
      end)

      expect(result).to eq('true/ractor_probe')
      expect(styles.admonition?('ractor_probe')).to be(false)
    end
  end

  describe '.register (extension)' do
    it 'appends new values to a list convention and records the layer' do
      described_class.register(:asciidoc, layer: :house,
                                          admonition_styles: %w[danger safety])

      styles = described_class.fetch(:asciidoc, :admonition_styles)
      expect(styles).to include('note', 'danger', 'safety')
      expect(described_class.origin(:asciidoc, :admonition_styles)).to eq(:house)
      expect(described_class.layers(:asciidoc)).to include(:default, :house)
      expect(described_class.query(:asciidoc, :admonition_styles, 'note').layer)
        .to eq(:default)
      expect(described_class.query(:asciidoc, :admonition_styles, 'danger').layer)
        .to eq(:house)
    end

    it 'does not duplicate an existing value' do
      described_class.register(:asciidoc, layer: :house,
                                          admonition_styles: %w[note danger])

      expect(described_class.fetch(:asciidoc, :admonition_styles).count('note')).to eq(1)
    end

    it 'merges unseen keys into a mapping convention' do
      described_class.register(:asciidoc, layer: :house,
                                          block_delimiters: { '~' => :example })

      delimiters = described_class.fetch(:asciidoc, :block_delimiters)
      expect(delimiters['-']).to eq(:source_code)
      expect(delimiters['~']).to eq(:example)
      expect(described_class.query(:asciidoc, :block_delimiters, '-').layer)
        .to eq(:default)
      expect(described_class.query(:asciidoc, :block_delimiters, '~').layer)
        .to eq(:house)
    end

    it 'adds a new convention kind' do
      described_class.register(:asciidoc, layer: :house,
                                          custom_markers: %w[alpha beta])

      expect(described_class.fetch(:asciidoc, :custom_markers))
        .to eq(%w[alpha beta])
    end

    it 'accepts convention data as a positional hash' do
      described_class.register(:markdown, { 'macros' => %w[include] },
                               layer: :house)

      expect(described_class.fetch(:markdown, :macros)).to eq(%w[include])
    end

    it 'rejects extending a convention with a different data shape' do
      expect do
        described_class.register(:asciidoc, layer: :house,
                                            admonition_styles: { 'note' => 'x' })
      end.to raise_error(ArgumentError, /cannot extend/)
    end

    it 'rejects empty convention data' do
      expect do
        described_class.register(:asciidoc, layer: :house)
      end.to raise_error(ArgumentError, /no conventions/)
    end

    it 'returns a new frozen registry without mutating the old one' do
      registry = described_class.default_registry
      extended = registry.register(:asciidoc, layer: :house,
                                              admonition_styles: %w[danger])

      expect(registry).to be_frozen
      expect(extended).to be_frozen
      expect(registry.fetch(:asciidoc, :admonition_styles)).not_to include('danger')
      expect(extended.fetch(:asciidoc, :admonition_styles)).to include('danger')
      expect(described_class.default_registry).to equal(registry)
    end
  end

  describe '.override' do
    it 'replaces the convention data for a kind' do
      described_class.override(:markdown, layer: :house,
                                          admonition_styles: %w[note])

      expect(described_class.fetch(:markdown, :admonition_styles)).to eq(['note'])
      expect(described_class.origin(:markdown, :admonition_styles)).to eq(:house)
      expect(described_class.known?(:markdown, :admonition_styles, 'note')).to be(true)
      expect(described_class.known?(:markdown, :admonition_styles, 'tip')).to be(false)
    end

    it 'replaces a whole mapping' do
      described_class.override(:asciidoc, layer: :house,
                                          block_delimiters: { '~' => :example })

      expect(described_class.fetch(:asciidoc, :block_delimiters))
        .to eq({ '~' => :example })
    end

    it 'returns a new registry' do
      base = described_class.default_registry
      overridden = base.override(:markdown, layer: :house,
                                            admonition_styles: %w[note])

      expect(base.fetch(:markdown, :admonition_styles)).to include('tip')
      expect(overridden.fetch(:markdown, :admonition_styles)).to eq(['note'])
    end
  end

  describe 'unknown-value diagnostics' do
    it 'reports an unknown value with format, layer and position' do
      result = described_class.query(:asciidoc, :admonition_styles, 'danger',
                                     line: 4, column: 3, path: 'doc.adoc')

      expect(result.known?).to be(false)
      expect(result.value).to be_nil
      expect(result.layer).to eq(:default)
      expect(result.diagnostics.length).to eq(1)

      diagnostic = result.diagnostics.first
      expect(diagnostic).to be_a(Ceradoc::Conventions::Diagnostic)
      expect(diagnostic.code).to eq(Ceradoc::Conventions::Diagnostic::UNKNOWN_VALUE)
      expect(diagnostic.format).to eq('asciidoc')
      expect(diagnostic.layer).to eq('default')
      expect(diagnostic.kind).to eq('admonition_styles')
      expect(diagnostic.value).to eq('danger')
      expect(diagnostic.line).to eq(4)
      expect(diagnostic.column).to eq(3)
      expect(diagnostic.path).to eq('doc.adoc')
      expect(diagnostic.located?).to be(true)
      expect(diagnostic.message).to include('admonition_styles')
      expect(diagnostic.message).to include('asciidoc')
      expect(diagnostic.message).to include('layer default')
      expect(diagnostic.to_s).to include('doc.adoc:4:3')
      expect(diagnostic.to_s).to include('[CONV001]')
    end

    it 'carries the override layer origin when reporting an unknown value' do
      described_class.override(:markdown, layer: :house,
                                          admonition_styles: %w[note])

      diagnostic = described_class.validate(:markdown, :admonition_styles, 'tip',
                                            line: 2).first

      expect(diagnostic.layer).to eq('house')
      expect(diagnostic.line).to eq(2)
    end

    it 'returns no diagnostics for a known value' do
      result = described_class.query(:asciidoc, :admonition_styles, 'note')

      expect(result.known?).to be(true)
      expect(result.value).to eq('note')
      expect(result.diagnostics).to eq([])
      expect(described_class.validate(:asciidoc, :admonition_styles, 'note')).to eq([])
    end

    it 'reports an unknown convention kind with format and layer' do
      diagnostic = described_class.validate(:asciidoc, :nosuchkind, 'x',
                                            line: 1).first

      expect(diagnostic.code).to eq(Ceradoc::Conventions::Diagnostic::UNKNOWN_KIND)
      expect(diagnostic.format).to eq('asciidoc')
      expect(diagnostic.layer).to eq('default')
      expect(diagnostic.kind).to eq('nosuchkind')
      expect(diagnostic.line).to eq(1)
    end

    it 'reports an unknown format' do
      diagnostic = described_class.query(:nosuchformat, :macros, 'x',
                                         path: 'doc.unknown').diagnostics.first

      expect(diagnostic.code).to eq(Ceradoc::Conventions::Diagnostic::UNKNOWN_FORMAT)
      expect(diagnostic.format).to eq('nosuchformat')
      expect(diagnostic.path).to eq('doc.unknown')
      expect(diagnostic.located?).to be(true)
    end

    it 'keeps diagnostics unlocated when no position is supplied' do
      diagnostic = described_class.query(:asciidoc, :admonition_styles, 'danger')
                                  .diagnostics.first

      expect(diagnostic.located?).to be(false)
      expect(diagnostic.to_s).to start_with('[CONV001]')
    end

    it 'serializes a diagnostic through the lutaml framework' do
      diagnostic = described_class.query(:asciidoc, :admonition_styles, 'danger',
                                         line: 7, column: 2).diagnostics.first

      expect(Ceradoc::Conventions::Diagnostic.from_json(diagnostic.to_json))
        .to eq(diagnostic)
    end

    it 'keeps the diagnostic serializer free of hand-rolled methods' do
      diagnostic = Ceradoc::Conventions::Diagnostic
      %i[to_h from_h to_hash from_hash to_json from_json serialize deserialize].each do |name|
        expect(diagnostic.method_defined?(name) &&
               diagnostic.instance_method(name).owner.equal?(diagnostic)).to be(false)
      end
    end
  end

  describe 'Ractor safety' do
    it 'keeps convention data deeply frozen and shareable' do
      tables = described_class::Defaults::TABLES

      expect(tables).to be_frozen
      expect(tables[:asciidoc]).to be_frozen
      expect(tables[:asciidoc][:admonition_styles]).to be_frozen
      expect(tables[:asciidoc][:admonition_styles].first).to be_frozen
      expect(tables[:markdown][:paragraph_prefixes]).to be_frozen
      expect(Ractor.shareable?(tables)).to be(true)
      expect(described_class.fetch(:asciidoc, :admonition_styles)).to be_frozen
      expect(described_class.fetch(:markdown, :paragraph_prefixes)).to be_frozen
    end

    it 'keeps runtime registration inside the registering Ractor' do
      conventions = described_class
      conventions.registry # load on the main Ractor before spawning
      result = ractor_value(Ractor.new(conventions) do |api|
        api.register(:asciidoc, layer: :probe, admonition_styles: %w[probe])
        [api.known?(:asciidoc, :admonition_styles, 'probe'),
         api.origin(:asciidoc, :admonition_styles).to_s].join('/')
      end)

      expect(result).to eq('true/probe')
      expect(described_class.known?(:asciidoc, :admonition_styles, 'probe')).to be(false)
    end

    it 'shares the frozen default registry across Ractors' do
      conventions = described_class
      conventions.registry
      result = ractor_value(Ractor.new(conventions) do |api|
        registry = api.default_registry
        [registry.frozen?, Ractor.shareable?(registry),
         registry.fetch(:asciidoc, :admonition_styles).include?('note')].join('/')
      end)

      expect(result).to eq('true/true/true')
    end
  end
end
