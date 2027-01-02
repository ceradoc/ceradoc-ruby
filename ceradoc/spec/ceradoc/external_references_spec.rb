# frozen_string_literal: true

require 'spec_helper'
require 'digest'
require 'fileutils'
require 'tmpdir'

RSpec.describe 'Ceradoc::ExternalReferences' do
  let(:dir) { Dir.mktmpdir('ceradoc-extrefs') }

  after { FileUtils.remove_entry(dir) }

  def write(name, content)
    path = File.join(dir, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
    path
  end

  it 'checks references without loading content' do
    write('figure.svg', "<svg xmlns='http://www.w3.org/2000/svg'/>")
    write('data.yaml', "key: value\n")
    doc = write('document.adoc', <<~ADOC)
      = Title

      image::figure.svg[Figure]

      [data2text,data=data.yaml]
      ----
      body
      ----

      image::missing.png[Missing]
    ADOC

    report = Ceradoc.check_refs(doc)

    expect(report.references.map(&:kind)).to include('image', 'data')
    image = report.references.find { |ref| ref.target == 'figure.svg' }
    expect(image.checked).to be(true)
    expect(image.checked?).to be(true)
    expect(image.state).to eq('checked')
    expect(image.media_type).to eq('image/svg+xml')
    expect(image.realized).to be(false)
    expect(image.content).to be_nil

    missing = report.references.find { |ref| ref.target == 'missing.png' }
    expect(missing.checked).to be(false)
    expect(missing.checked?).to be(false)
    expect(missing.state).to eq('missing')
    expect(missing.element_path).to include('Image')

    diagnostic = report.diagnostics.find { |item| item.target == 'missing.png' }
    expect(diagnostic.code).to eq('ref_missing')
    expect(diagnostic.severity).to eq('error')
    expect(diagnostic.source).to eq(doc)
    expect(diagnostic.line).to eq(10)
    expect(diagnostic.column).to eq(8)
  end

  it 'reports a missing include with checked=false and a diagnostic' do
    doc = write('document.adoc', <<~ADOC)
      = Title

      include::missing.adoc[]
    ADOC

    report = Ceradoc.check_refs(doc)
    include_ref = report.references.find { |ref| ref.kind == 'include' }

    expect(include_ref.checked).to be(false)
    expect(report.missing.map(&:target)).to include('missing.adoc')
    expect(report.errors.map(&:code)).to include('ref_missing')
  end

  it 'resolves block data files against the root document directory in templates' do
    write('schemas.yaml', "schemas:\n  - id: one\n")
    write('templates/annex.adoc', <<~ADOC)
      [data2text,data=schemas.yaml]
      ----
      body
      ----
    ADOC
    doc = write('document.adoc', "= Title\n\ninclude::templates/annex.adoc[]\n")

    registry = Ceradoc::ExternalReferences::ValidatorRegistry.default_registry
    report = Ceradoc.validate_refs(doc, validators: registry)
    data_ref = report.references.find do |ref|
      ref.kind == 'data' && ref.target == 'schemas.yaml'
    end

    expect(data_ref).not_to be_nil
    expect(data_ref.source).to eq(File.join(dir, 'templates', 'annex.adoc'))
    expect(data_ref.resolved_path).to eq(File.join(dir, 'schemas.yaml'))
    expect(data_ref.state).to eq('validated')
    expect(report.errors).to be_empty
  end

  it 'blocks includes escaping the base directory unless allowed' do
    write('shared/inc.adoc', "Included text.\n")
    doc = write('docs/document.adoc', "= Title\n\ninclude::../shared/inc.adoc[]\n")

    blocked = Ceradoc.check_refs(doc)
    blocked_ref = blocked.references.find { |ref| ref.kind == 'include' }

    expect(blocked_ref.checked).to be(false)
    expect(blocked_ref.resolution_error).to include('Unsafe include path blocked')
    expect(blocked.errors.map(&:code)).to include('ref_unsafe')

    allowed = Ceradoc.check_refs(doc, allow_unsafe: true)
    allowed_ref = allowed.references.find { |ref| ref.kind == 'include' }

    expect(allowed_ref.checked).to be(true)
  end

  it 'collects references from a CoreModel document' do
    write('figure.svg', "<svg xmlns='http://www.w3.org/2000/svg'/>")
    doc = write('document.adoc', "= Title\n\nimage::figure.svg[Figure]\n")
    core = Ceradoc.parse(File.read(doc), format: :asciidoc)

    report = Ceradoc.check_refs(core, source: doc, base_dir: dir)
    image = report.references.find { |ref| ref.target == 'figure.svg' }

    expect(image).not_to be_nil
    expect(image.resolved_path).to eq(File.join(dir, 'figure.svg'))
    expect(image.checked).to be(true)
    expect(image.line).to eq(3)
  end
end

RSpec.describe 'Ceradoc::ExternalReferences validation and realization' do
  let(:dir) { Dir.mktmpdir('ceradoc-extrefs') }

  after { FileUtils.remove_entry(dir) }

  def write(name, content)
    path = File.join(dir, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
    path
  end

  it 'validates JSON and arbitrary extension hooks' do
    write('bad.json', '{"a": }')
    write('model.lml', "model: {}\n")
    doc = write('document.adoc', <<~ADOC)
      = Title

      [data2text,data=bad.json]
      ----
      body
      ----

      [data2text,data=model.lml]
      ----
      body
      ----
    ADOC

    registry = Ceradoc::ExternalReferences::ValidatorRegistry.new
    registry.register('json', Ceradoc::ExternalReferences::Validators::Json.new,
                      name: 'json')
    registry.register('lml', lambda do |ref|
      Ceradoc::ExternalReferences::Diagnostic.new(
        code: 'invalid_lml', severity: 'error',
        message: "bad LML #{ref.target}", validator: 'lml'
      )
    end, name: 'lml')
    report = Ceradoc.validate_refs(doc, validators: registry)

    expect(report.errors.map(&:code)).to include('invalid_json', 'invalid_lml')
    expect(report.invalid.map(&:target)).to contain_exactly('bad.json', 'model.lml')
  end

  it 'tracks remote references as external without missing diagnostics' do
    doc = write('document.adoc', "= Title\n\nimage::https://example.com/a.svg[A]\n")

    report = Ceradoc.check_refs(doc)
    ref = report.references.first

    expect(ref.external?).to be(true)
    expect(ref.uri).to eq('https://example.com/a.svg')
    expect(report.external_references).to include(ref)
    expect(report.missing).to be_empty
    expect(report.errors).to be_empty
  end

  it 'validates structured data with the registered validator hooks' do
    write('schemas.yaml', "schemas:\n  - id: one\n")
    write('bad.yaml', "schemas: [\n")
    doc = write('document.adoc', <<~ADOC)
      = Title

      [data2text,data=schemas.yaml]
      ----
      body
      ----

      [data2text,data=bad.yaml]
      ----
      body
      ----
    ADOC

    registry = Ceradoc::ExternalReferences::ValidatorRegistry.default_registry
    report = Ceradoc.validate_refs(doc, validators: registry)

    good = report.references.find { |ref| ref.target == 'schemas.yaml' }
    expect(good.checked).to be(true)
    expect(good.validated).to be(true)
    expect(good.state).to eq('validated')

    bad = report.references.find { |ref| ref.target == 'bad.yaml' }
    expect(bad.state).to eq('invalid')
    expect(bad.diagnostics.map(&:code)).to include('invalid_yaml')
    expect(report.errors.map(&:code)).to include('invalid_yaml')
  end

  it 'turns a validator exception into a structured diagnostic with repair' do
    write('figure.svg', "<svg>\u0001</svg>")
    doc = write('document.adoc', "= Title\n\nimage::figure.svg[Figure]\n")
    figure_path = File.join(dir, 'figure.svg')

    registry = Ceradoc::ExternalReferences::ValidatorRegistry.new
    registry.register('image/svg+xml', lambda do |reference|
      raise Ceradoc::ExternalReferences::ValidatorError.new(
        'malformed XML control character',
        repair: "claricle repair --profile svg #{reference.resolved_path}",
        source: reference.resolved_path, line: 58, column: 23
      )
    end, name: 'claricle')

    report = Ceradoc.validate_refs(doc, validators: registry)
    diagnostic = report.errors.find { |item| item.code == 'ref_validator_error' }

    expect(diagnostic).not_to be_nil
    expect(diagnostic.source).to eq(figure_path)
    expect(diagnostic.line).to eq(58)
    expect(diagnostic.column).to eq(23)
    expect(diagnostic.validator).to eq('claricle')
    expect(diagnostic.repair).to include('claricle repair --profile svg')
    expect(report.references.first.state).to eq('invalid')
  end

  it 'realizes reference content only on demand and internalizes all' do
    write('figure.svg', '<svg/>')
    doc = write('document.adoc', "= Title\n\nimage::figure.svg[Figure]\n")
    report = Ceradoc.check_refs(doc)

    reference = report.references.first
    expect(reference.realized).to be(false)
    expect(Ceradoc::ExternalReferences.realize(reference)).to eq('<svg/>')
    expect(reference.realized).to be(true)
    expect(reference.checksum).to eq(Digest::SHA256.hexdigest('<svg/>'))

    report2 = Ceradoc.check_refs(doc)
    Ceradoc.realize_all(report2)
    expect(report2.references.first.realized).to be(true)
    expect(report2.references.first.content).to eq('<svg/>')
  end
end

RSpec.describe 'Ceradoc::ExternalReferences cache and edges' do
  let(:dir) { Dir.mktmpdir('ceradoc-extrefs') }

  after { FileUtils.remove_entry(dir) }

  def write(name, content)
    path = File.join(dir, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
    path
  end

  def ractor_value(ractor)
    if Gem::Version.new(RUBY_VERSION) >= Gem::Version.new('4.0')
      ractor.value
    else
      ractor.take
    end
  end

  it 'caches validation metadata per Ractor without retaining content' do
    Ceradoc::ExternalReferences.clear_cache!
    write('schemas.yaml', "schemas:\n  - id: one\n")
    doc = write('document.adoc', <<~ADOC)
      = Title

      [data2text,data=schemas.yaml]
      ----
      body
      ----
    ADOC
    calls = 0
    registry = Ceradoc::ExternalReferences::ValidatorRegistry.new
    registry.register('yaml', lambda do |_ref|
      calls += 1
      nil
    end, name: 'counter')

    first = Ceradoc.validate_refs(doc, validators: registry)
    ref = first.references.first
    expect(ref.state).to eq('validated')
    expect(ref.realized).to be(false)
    expect(ref.content).to be_nil
    expect(calls).to eq(1)
    expect(Ceradoc::ExternalReferences.cache.size).to be >= 1

    Ceradoc.validate_refs(doc, validators: registry)
    expect(calls).to eq(1)

    Ceradoc::ExternalReferences.clear_cache!
    expect(Ceradoc::ExternalReferences.cache.size).to eq(0)
    Ceradoc.validate_refs(doc, validators: registry)
    expect(calls).to eq(2)
  end

  it 'clears transient content realized by a built-in validator' do
    Ceradoc::ExternalReferences.clear_cache!
    write('schemas.yaml', "schemas:\n  - id: one\n")
    doc = write('document.adoc', <<~ADOC)
      = Title

      [data2text,data=schemas.yaml]
      ----
      body
      ----
    ADOC

    report = Ceradoc.validate_refs(doc)
    ref = report.references.first

    expect(ref.state).to eq('validated')
    expect(ref.realized).to be(false)
    expect(ref.content).to be_nil
  end

  it 'keeps registry and cache state isolated per Ractor' do
    Ceradoc::ExternalReferences.cache.store([:probe], [])
    value = ractor_value(Ractor.new do
      Ceradoc::ExternalReferences.cache.fetch([:probe])
    end)

    expect(value).to be_nil
  end

  it 'matches validator keys when the media type carries parameters' do
    registry = Ceradoc::ExternalReferences::ValidatorRegistry.new
    registry.register('image/svg+xml', ->(_ref) { [] }, name: 'svg')
    ref = Ceradoc::ExternalReferences::Reference.new(
      kind: 'image', target: 'a.svg',
      media_type: 'image/svg+xml; charset=utf-8'
    )

    expect(registry.for(ref).map(&:name)).to eq(['svg'])
  end

  it 'builds and validates a node from a CoreModel image_ref edge' do
    write('figure.svg', "<svg xmlns='http://www.w3.org/2000/svg'/>")
    core = Ceradoc.parse("= Title\n\nimage::figure.svg[Figure]\n",
                         format: :asciidoc)
    image = core.children.find do |child|
      child.is_a?(Ceradoc::CoreModel::Image)
    end
    edge = image.derive_edge
    registry = Ceradoc::ExternalReferences::ValidatorRegistry.new
    registry.register('image/svg+xml', lambda do |ref|
      Ceradoc::ExternalReferences::Diagnostic.new(
        code: 'svg_checked', severity: 'warning',
        message: "checked #{ref.target}"
      )
    end, name: 'svg')

    node = Ceradoc::ExternalReferences.check_edge(
      edge,
      source: File.join(dir, 'document.adoc'), line: 3,
      base_dir: dir, validators: registry
    )

    expect(node.kind).to eq('image')
    expect(node.resolved_path).to eq(File.join(dir, 'figure.svg'))
    expect(node.checked).to be(true)
    expect(node.state).to eq('validated')
    expect(node.diagnostics.map(&:code)).to include('svg_checked')
  end
end

RSpec.describe 'Ceradoc.manifest external-asset manifest' do
  let(:dir) { Dir.mktmpdir('ceradoc-manifest') }

  after { FileUtils.remove_entry(dir) }

  def write(name, content)
    path = File.join(dir, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, content)
    path
  end

  it 'lists assets from included templates with checksums and check/validate state' do
    svg = "<svg xmlns='http://www.w3.org/2000/svg'/>"
    yaml = "schemas:\n  - id: one\n"
    write('figure.svg', svg)
    write('schemas.yaml', yaml)
    write('templates/annex.adoc', <<~ADOC)
      image::figure.svg[Figure]

      [data2text,data=schemas.yaml]
      ----
      body
      ----

      image::missing.png[Missing]
    ADOC
    doc = write('document.adoc', "= Title\n\ninclude::templates/annex.adoc[]\n")

    report = Ceradoc.manifest(doc)

    expected_checksum = Digest::SHA256.hexdigest(svg)
    image = report.references.find { |ref| ref.kind == 'image' && ref.target == 'figure.svg' }
    expect(image).not_to be_nil
    expect(image.resolved_path).to eq(File.join(dir, 'figure.svg'))
    expect(image.media_type).to eq('image/svg+xml')
    expect(image.checksum).to eq(expected_checksum)
    expect(image.size).to eq(svg.bytesize)
    expect(image.checked?).to be(true)
    expect(image.realized).to be(false)
    expect(image.content).to be_nil

    data = report.references.find { |ref| ref.kind == 'data' && ref.target == 'schemas.yaml' }
    expect(data.checksum).to eq(Digest::SHA256.hexdigest(yaml))
    expect(data.source).to eq(File.join(dir, 'templates', 'annex.adoc'))

    missing = report.references.find { |ref| ref.target == 'missing.png' }
    expect(missing.checked?).to be(false)
    expect(missing.checksum).to be_nil
    expect(report.errors.map(&:code)).to include('ref_missing')
  end
end
