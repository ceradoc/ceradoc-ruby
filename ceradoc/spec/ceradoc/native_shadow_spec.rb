# frozen_string_literal: true

require 'json'
require 'yaml'

# Shadow lane for the Ruby native binding (#543): the Rust engine's
# parse/inflate/compile output must equal the pure-Ruby lane's output
# over every sealed AsciiDoc vector. Skipped when the extension is not
# built; REQUIRE_NATIVE=1 turns the skip into a hard failure (used by
# the dedicated native CI lane).
#
# Which (format, layer) lanes are compared is read from the sealed
# manifest's `native_reach` (roundtrip/vectors/manifest.yml, written by
# `rake roundtrip:vectors:seal` from
# Ceradoc::Roundtrip::Vector::Capabilities::NATIVE_REACH). A lane the
# manifest does not declare native is reported as *not covered* — a
# pending example naming the gap — never as a pass.
#
# The lanes whose CoreModel transform and serializer exist in Rust, keyed by
# the label the bindings-lane block iterates. Each row names its Ruby
# serializer (the reference the native bytes are compared against), its sealed
# hub vector count, and the engine surface to drive.
#
# The serializer is a class NAME, resolved where it is used: the format modules
# autoload, and this table is built at load time, before any of them has been
# reached. The same indirection `Vector::Capabilities` uses for its roots.
HUB_LANES = {
  'latex' => {
    vectors: 27,
    serializer: 'Ceradoc::Latex',
    parse_to_core: ->(engine, input) { engine.parse_latex_to_core(input) },
    serialize_core: ->(engine, core_json) { engine.serialize_core_to_latex(core_json) },
    to_text: ->(engine, input) { engine.to_latex(input) }
  },
  'selagraph' => {
    vectors: 28,
    serializer: 'Ceradoc::Selagraph',
    parse_to_core: ->(engine, input) { engine.parse_selagraph_to_core(input) },
    serialize_core: ->(engine, core_json) { engine.serialize_core_to_selagraph(core_json) },
    to_text: ->(engine, input) { engine.to_selagraph(input) }
  },
  'rst' => {
    vectors: 38,
    serializer: 'Ceradoc::Rst',
    parse_to_core: ->(engine, input) { engine.parse_rst_to_core(input) },
    serialize_core: ->(engine, core_json) { engine.serialize_core_to_rst(core_json) },
    to_text: ->(engine, input) { engine.to_rst(input) }
  },
  'cham' => {
    vectors: 20,
    serializer: 'Ceradoc::Cham',
    parse_to_core: ->(engine, input) { engine.parse_cham_to_core(input) },
    serialize_core: ->(engine, core_json) { engine.serialize_core_to_cham(core_json) },
    to_text: ->(engine, input) { engine.to_cham(input) }
  }
}.freeze

# The binary container formats' hub lanes (ceradoc/ceradoc-rs#31
# milestone 4). Their vector inputs are OPC package bytes and there is no
# format-model (`.parg`) layer. ODT is input-only in both runtimes, so its
# hub vector pins parse-to-CoreModel only; DOCX's hub lane carries the
# package serializer too.
CONTAINER_HUB_LANES = {
  'odt' => {
    vectors: 2,
    parse_to_core: ->(engine, bytes) { engine.parse_odt_to_core(bytes) }
  },
  'docx' => {
    vectors: 10,
    parse_to_core: ->(engine, bytes) { engine.parse_docx_to_core(bytes) },
    serialize_core: ->(engine, core_json) { engine.serialize_core_to_docx(core_json) }
  }
}.freeze

RSpec.describe 'Ceradoc::Native shadow lane' do
  vectors_root = File.expand_path(
    '../../../roundtrip/vectors/asciidoc/format-model', __dir__
  )

  # Native reach per (format, layer) as the sealed manifest states it.
  native_reach = YAML.safe_load_file(
    File.expand_path('../../../roundtrip/vectors/manifest.yml', __dir__)
  ).fetch('native_reach')

  # `parse` names the format-model layer, `hub` the hub layer, `mirror` the
  # serializer-only Mirror layer.
  reach_key = { 'format-model' => 'parse', 'hub' => 'hub', 'mirror' => 'mirror' }.freeze

  native_layer = lambda do |format, layer|
    native_reach.fetch(format).fetch(reach_key.fetch(layer), false)
  end

  not_covered = lambda do |format, layer|
    "not covered: the sealed manifest declares no native #{layer} lane for #{format} " \
      '(native_reach in roundtrip/vectors/manifest.yml)'
  end

  # The lanes this spec compares natively, as "<layer>/<format>", kept in
  # step with the manifest by the reach example below.
  compared_lanes = %w[format-model/asciidoc hub/asciidoc format-model/markdown hub/markdown]

  # The engine compiles the HTML layer out on Windows, so the HTML hub lane
  # and the HTML-sourced Mirror vectors cannot be compared natively there.
  windows_host = Gem.win_platform?

  # The sealed hub vectors whose table cells hold a bullet list
  # (ceradoc/ceradoc-ruby#704): both lanes refuse them with the MDTBL001
  # policy error, so they are the entries retired from
  # adoc_to_markdown_expected.json.
  nested_cell_vectors = %w[
    roundtrip/corpus/iso/rice2023/body/body-fr.adoc
    roundtrip/corpus/iso/rice2023/sections-en/04-specifications.adoc
    roundtrip/corpus/iso/rice2023/sections-fr/04-specifications.adoc
  ].freeze

  around do |example|
    if Ceradoc::Native.available?
      example.run
    elsif ENV['REQUIRE_NATIVE'] == '1'
      raise 'ceradoc native extension missing but REQUIRE_NATIVE=1'
    else
      skip 'ceradoc native extension not built'
    end
  end

  let(:artifact) do
    File.read(Ceradoc::AsciiDoc::Parser::GrammarBackend::ARTIFACT_PATH)
  end

  it 'refuses an unknown OSCAL format and an unprojectable CoreModel node natively' do
    expect { Ceradoc::Native.core_to_oscal('{"type":"DocumentElement","children":[]}', 'toml', pretty: true) }
      .to raise_error(RuntimeError, /Unsupported OSCAL output format/)
    expect { Ceradoc::Native.oscal_from_core('{"type":"BoldElement","children":[]}') }
      .to raise_error(RuntimeError, /Unsupported CoreModel node for OSCAL/)
  end

  it 'compares exactly the (format, layer) lanes the manifest declares native' do
    declared = native_reach.flat_map do |format, reach|
      # OSCAL is serializer-only: recorded in reach but it seals no vectors.
      next [] if format == 'oscal'

      reach.filter_map { |key, native| "#{reach_key.key(key)}/#{format}" if native }
    end
    expect(compared_lanes.sort).to eq(declared.sort)
  end

  # OSCAL is serializer-only (no parse lane): the manifest records it as
  # parse=false, hub=true, and the engine's CoreModel -> OSCAL serializer
  # is proven against the shared fixture instead of corpus vectors.
  it 'records OSCAL as a serializer-only lane in the manifest' do
    expect(native_reach.fetch('oscal')).to eq('parse' => false, 'hub' => true)
  end

  it 'matches the Ruby OSCAL serializer for the shared fixture' do
    fixture_path = File.expand_path('../fixtures/oscal_expected.json', __dir__)
    fixture = JSON.parse(File.read(fixture_path))
    failures = []

    fixture.each do |name, entry|
      core_json = JSON.generate(entry.fetch('core'))
      actual_uuid = JSON.parse(Ceradoc::Native.oscal_from_core(core_json)).fetch('uuid')
      failures << "#{name}: uuid native=#{actual_uuid} ruby=#{entry.fetch('uuid')}" unless
        actual_uuid == entry.fetch('uuid')

      expectations = {
        'json_compact' => [['json', false, nil], entry.fetch('json_compact')],
        'json_pretty' => [['json', true, nil], entry.fetch('json_pretty')],
        'yaml' => [['yaml', true, nil], entry.fetch('yaml')],
        'xml' => [['xml', true, nil], entry.fetch('xml')]
      }
      if entry.key?('json_pretty_explicit_uuid')
        expectations['json_pretty_explicit_uuid'] = [
          ['json', true, '11111111-1111-5111-8111-111111111111'],
          entry.fetch('json_pretty_explicit_uuid')
        ]
      end
      expectations.each do |label, ((format, pretty, uuid), expected)|
        actual = Ceradoc::Native.core_to_oscal(core_json, format, pretty: pretty, uuid: uuid)
        next if actual == expected

        failures << "#{name}: #{label} #{first_byte_difference(actual, expected)}"
      end
    end

    expect(failures).to be_empty, failures.first(5).join("\n")
  end

  def with_engine(artifact_json)
    engine = Ceradoc::Native::Engine.new(artifact_json)
    yield engine
  ensure
    engine&.close
  end

  def vector_files(root)
    Dir.glob(File.join(root, '**/*.json'))
  end

  it 'matches the sealed AsciiDoc format-model vectors' do
    files = vector_files(vectors_root)
    expect(files.size).to be >= 100

    with_engine(artifact) do |engine|
      failures = files.filter_map do |json_path|
        input = File.read(json_path.sub(/\.json\z/, '.input'))
        expected = JSON.parse(File.read(json_path))
        actual = JSON.parse(engine.parse_document(input))
        json_path unless actual == expected
      end

      expect(failures).to be_empty, failures.first(5).join("\n")
    end
  end

  it 'materializes the native JSON through the generated lutaml loader' do
    files = vector_files(vectors_root)
    failures = []

    with_engine(artifact) do |engine|
      files.each do |json_path|
        input = File.read(json_path.sub(/\.json\z/, '.input'))
        expected = Ceradoc::Native::Materializer.from_json('adoc', File.read(json_path))
        actual = engine.parse_document(input, Ceradoc::AsciiDoc::Model::Document)
        failures << json_path unless actual.is_a?(Ceradoc::AsciiDoc::Model::Document)
        failures << "#{json_path} (serialization)" unless actual.to_adoc == expected.to_adoc
      end
    end

    expect(failures).to be_empty, failures.first(5).join("\n")
  end

  it 'matches the sealed AsciiDoc -> CoreModel hub vectors' do
    hub_root = File.expand_path(
      '../../../roundtrip/vectors/asciidoc/hub', __dir__
    )
    files = vector_files(hub_root)
    expect(files.size).to eq(130)

    with_engine(artifact) do |engine|
      mismatches = files.filter_map do |json_path|
        input = File.read(json_path.sub(/\.json\z/, '.input'))
        expected = JSON.parse(File.read(json_path))
        actual_json = engine.parse_to_core(input)
        actual = Ceradoc::Native::Materializer.from_json('core', actual_json)
        json_path unless JSON.parse(actual.to_json) == expected
      end
      expect(mismatches).to be_empty, mismatches.first(5).join("\n")
    end
  end

  # Sealed hub vectors the pinned engine's AsciiDoc output does not reproduce,
  # each with the issue that tracks it. Every other vector is compared hard;
  # the ratchet example below fails when a listed vector starts agreeing, so
  # this list can only shrink. Never add an entry to make CI green.
  native_divergences = {}.freeze

  def vector_rel(json_path, root)
    json_path.delete_prefix("#{root}/").delete_suffix('.json')
  end

  # The first differing node of two JSON trees, with its path.
  def first_json_difference(actual, expected, path = '$')
    return nil if actual == expected

    if actual.is_a?(Hash) && expected.is_a?(Hash)
      (actual.keys | expected.keys).each do |key|
        next if actual[key] == expected[key]

        return "#{path}.#{key}: native=#{actual[key].inspect} ruby=#{expected[key].inspect}" unless actual.key?(key) && expected.key?(key)

        nested = first_json_difference(actual[key], expected[key], "#{path}.#{key}")
        return nested if nested
      end
      nil
    elsif actual.is_a?(Array) && expected.is_a?(Array)
      [actual.size, expected.size].max.times do |index|
        next if actual[index] == expected[index]

        return "#{path}[#{index}]: native=#{actual[index].inspect} " \
               "ruby=#{expected[index].inspect}"
      end
      nil
    else
      "#{path}: native=#{actual.inspect} ruby=#{expected.inspect}"
    end
  end

  # The first differing byte of two texts, with the line it sits on.
  def first_byte_difference(actual, expected)
    offset = actual.chars.zip(expected.chars).index { |a, b| a != b } ||
             [actual.length, expected.length].min
    "line #{actual[0...offset].count("\n") + 1} at byte #{offset}: " \
      "native=#{actual[offset, 60].inspect} ruby=#{expected[offset, 60].inspect}"
  end

  def ruby_adoc_output(json_path)
    core = Ceradoc::Native::Materializer.from_json('core', File.read(json_path))
    ruby_adoc_output_from_core(core)
  end

  def ruby_adoc_output_from_core(core)
    Ceradoc::AsciiDoc::Serializer.serialize(
      Ceradoc::AsciiDoc::Transform::FromCoreModel.transform(core)
    )
  end

  it 'round-trips AsciiDoc text through the Rust FromCoreModel + serializer' do
    hub_root = File.expand_path('../../../roundtrip/vectors/asciidoc/hub', __dir__)
    files = vector_files(hub_root)
    expect(files.size).to eq(130)

    with_engine(artifact) do |engine|
      failures = files.reject { |p| native_divergences.key?(vector_rel(p, hub_root)) }
                      .filter_map do |json_path|
        input = File.read(json_path.sub(/\.json\z/, '.input'))
        expected_json = ruby_adoc_output(json_path)
        expected_input = ruby_adoc_output_from_core(Ceradoc::AsciiDoc.parse_to_core(input))
        actual = engine.to_adoc(input)
        core_json_actual = engine.serialize_core_to_adoc(
          Ceradoc::Native::Materializer.from_json('core', File.read(json_path)).to_json
        )
        json_path unless actual == expected_input && core_json_actual == expected_json
      end
      expect(failures).to be_empty, failures.first(5).join("\n")
    end
  end

  it 'native divergences still diverge, so the list can only shrink' do
    hub_root = File.expand_path('../../../roundtrip/vectors/asciidoc/hub', __dir__)
    expect(native_divergences.keys.map { |rel| File.join(hub_root, "#{rel}.json") })
      .to all(satisfy { |path| File.exist?(path) })

    with_engine(artifact) do |engine|
      agreeing = native_divergences.keys.filter_map do |rel|
        json_path = File.join(hub_root, "#{rel}.json")
        input = File.read(json_path.sub(/\.json\z/, '.input'))
        expected = ruby_adoc_output(json_path)
        core_json = Ceradoc::Native::Materializer.from_json('core', File.read(json_path)).to_json
        rel if engine.to_adoc(input) == expected && engine.serialize_core_to_adoc(core_json) == expected
      end

      expect(agreeing).to eq([]), <<~TEXT
        these vectors now agree with the Ruby serializer — retire their entries:
          #{agreeing.join(', ')}
      TEXT
    end
  end

  it 'converts AsciiDoc to Markdown bytes-in/bytes-out identically to Ruby' do
    fixture_path = File.expand_path(
      '../fixtures/adoc_to_markdown_expected.json',
      __dir__
    )
    expected = JSON.parse(File.read(fixture_path))
    hub_root = File.expand_path('../../../roundtrip/vectors/asciidoc/hub', __dir__)

    with_engine(artifact) do |engine|
      failures = expected.filter_map do |rel, want|
        input = File.read(File.join(hub_root, "#{rel}.input"))
        actual = engine.convert_asciidoc_to_markdown(input)
        rel unless actual == want
      end
      expect(failures).to be_empty, failures.first(5).join("\n")
    end
  end

  # ceradoc/ceradoc-ruby#704, ceradoc/ceradoc-rs#49: a GFM table cell carries
  # inline content only. The engine refuses a cell holding nested block
  # content with the Ruby policy error's MDTBL001 message, on both the
  # bytes-in/bytes-out fast path and the CoreModel -> Markdown transform.
  it 'refuses nested table-cell content on the engine lane with MDTBL001' do
    hub_root = File.expand_path('../../../roundtrip/vectors/asciidoc/hub', __dir__)

    with_engine(artifact) do |engine|
      nested_cell_vectors.each do |rel|
        input = File.read(File.join(hub_root, "#{rel}.input"))
        expect { engine.convert_asciidoc_to_markdown(input) }
          .to raise_error(RuntimeError, /MDTBL001/), rel
      end
    end

    nested_cell_vectors.each do |rel|
      core_json = File.read(File.join(hub_root, "#{rel}.json"))
      expect { Ceradoc::Native.md_from_core(core_json) }
        .to raise_error(RuntimeError, /MDTBL001/), rel
    end
  end

  # The Ruby lane refuses the same documents from its own guard
  # (Ceradoc::Markdown.guard_nested_table_cell_content!), in the same words.
  it 'refuses nested table-cell content on the Ruby lane with MDTBL001' do
    hub_root = File.expand_path('../../../roundtrip/vectors/asciidoc/hub', __dir__)

    nested_cell_vectors.each do |rel|
      core = Ceradoc::Native::Materializer.from_json(
        'core', File.read(File.join(hub_root, "#{rel}.json"))
      )
      expect { Ceradoc::Markdown.serialize(core) }
        .to raise_error(Ceradoc::Markdown::Errors::UnsupportedFeatureError, /MDTBL001/), rel
    end
  end

  it 'converts Markdown to AsciiDoc bytes-in/bytes-out identically to Ruby' do
    fixture_path = File.expand_path(
      '../fixtures/markdown_to_asciidoc_expected.json',
      __dir__
    )
    expected = JSON.parse(File.read(fixture_path))
    hub_root = File.expand_path('../../../roundtrip/vectors/markdown/hub', __dir__)

    with_engine(artifact) do |engine|
      failures = expected.filter_map do |rel, want|
        input = File.read(File.join(hub_root, "#{rel}.input"))
        rel unless engine.convert_markdown_to_asciidoc(input) == want
      end
      expect(failures).to be_empty, failures.join(', ')
    end

    rel = 'edge/paragraph-no-trailing-newline'
    input = File.read(File.join(hub_root, "#{rel}.input"))
    expect(Ceradoc.convert(input, from: :markdown, to: :asciidoc)).to eq(expected[rel])
  end

  it 'exposes the raw tree and inflate surfaces from the handle-backed engine' do
    input = "= Title\n\nhello world\n"
    with_engine(artifact) do |engine|
      raw = engine.parse_shape('document', input)
      actual = JSON.parse(engine.inflate(raw))
      expected = JSON.parse(engine.parse_document(input))

      expect(actual).to eq(expected)
      expect(raw).to include('document')
    end
  end

  it 'compiles both sealed grammars to the Ruby compiler semantics hash' do
    {
      'adoc' => [
        File.expand_path('../../grammar/ceradoc-adoc.parg', __dir__),
        File.expand_path('../../grammar/ceradoc-adoc.artifact.json', __dir__),
        Ceradoc::AsciiDoc::Parser::GrammarBackend
      ],
      'markdown' => [
        File.expand_path('../../grammar/ceradoc-markdown.parg', __dir__),
        File.expand_path('../../grammar/ceradoc-markdown.artifact.json', __dir__),
        Ceradoc::Markdown::Parser::Grammar
      ]
    }.each do |label, (parg_path, artifact_path, backend)|
      bindings = JSON.parse(File.read(artifact_path))['model_bindings']
      native = JSON.parse(
        Ceradoc::Native.compile_artifact(File.read(parg_path), JSON.generate(bindings))
      )
      ruby = JSON.parse(backend.compile_source)

      expect(native['semantics_hash']).to eq(ruby['semantics_hash']), label
      expect(native['source_hash']).to eq(ruby['source_hash']), label
    end
  end

  it 'rejects unknown engine handles' do
    closed = Ceradoc::Native::Engine.new(artifact)
    closed.close
    expect { closed.parse_document('x') }
      .to raise_error(RuntimeError, /engine handle is closed/)
    expect { Ceradoc::Native.release_engine(0) }.not_to raise_error
  end

  it 'releases handles back to zero' do
    before = Ceradoc::Native.engine_count
    with_engine(artifact) do |_engine|
      expect(Ceradoc::Native.engine_count).to eq(before + 1)
    end
    expect(Ceradoc::Native.engine_count).to eq(before)
  end

  it 'materializes byte-identical model trees through the wire materializer' do
    with_engine(artifact) do |engine|
      files = vector_files(vectors_root)
      mismatches = files.filter_map do |json_path|
        input = File.read(json_path.sub(/\.json\z/, '.input'))
        expected = Ceradoc::Native::Materializer.from_json('adoc', File.read(json_path))
        actual = Ceradoc::Native::Materializer.from_json('adoc', engine.parse_document(input))
        json_path unless actual.to_json == expected.to_json
      end
      expect(mismatches).to be_empty, mismatches.first(5).join("\n")
    end
  end

  it 'routes the default AsciiDoc parse and parse_to_core lanes through the native engine' do
    input = "= Title\n\nhello *world*\n"
    parsed = Ceradoc::AsciiDoc.parse(input)
    expect(parsed.class).to eq(Ceradoc::AsciiDoc::Model::Document)
    expect(parsed.to_adoc).to include('hello *world*')

    core = Ceradoc::AsciiDoc.parse_to_core(input)
    expect(core.class).to eq(Ceradoc::CoreModel::DocumentElement)
    expect(core.to_json).to include('"type":"DocumentElement"')
  end

  context 'with the Markdown engine' do
    md_root = File.expand_path(
      '../../../roundtrip/vectors/markdown/format-model', __dir__
    )
    md_hub_root = File.expand_path('../../../roundtrip/vectors/markdown/hub', __dir__)

    it 'matches the sealed Markdown format-model vectors' do
      files = vector_files(md_root)
      expect(files.size).to eq(254)

      mismatches = files.filter_map do |json_path|
        input = File.read(json_path.sub(/\.json\z/, '.input'))
        expected = JSON.parse(File.read(json_path))
        actual = JSON.parse(Ceradoc::Native.parse_markdown(input))
        json_path unless actual == expected
      end
      expect(mismatches).to be_empty, mismatches.first(5).join("\n")
    end

    it 'materializes byte-identical Markdown model trees' do
      files = vector_files(md_root)
      mismatches = files.filter_map do |json_path|
        input = File.read(json_path.sub(/\.json\z/, '.input'))
        expected = JSON.parse(File.read(json_path))
        actual = Ceradoc::Native::Materializer.from_json(
          'md', Ceradoc::Native.parse_markdown(input)
        )
        json_path unless JSON.parse(actual.to_json) == expected
      end
      expect(mismatches).to be_empty, mismatches.first(5).join("\n")
    end

    it 'serializes every sealed Markdown format-model vector identically' do
      fixture = File.expand_path(
        '../fixtures/markdown_serialized.json', __dir__
      )
      expected = JSON.parse(File.read(fixture))
      failures = expected.filter_map do |rel, want|
        model_json = File.read(File.join(md_root, rel))
        actual = Ceradoc::Native.serialize_markdown_model(model_json)
        rel unless actual == want
      end
      expect(failures).to be_empty, failures.first(5).join("\n")
    end

    it 'matches the Ruby Markdown -> CoreModel transform for every sealed hub vector' do
      files = vector_files(md_root)
      mismatches = files.filter_map do |json_path|
        rel = json_path.delete_prefix("#{md_root}/")
        expected = JSON.parse(File.read(File.join(md_hub_root, rel)))
        actual = JSON.parse(Ceradoc::Native.md_to_core(File.read(json_path)))
        rel unless actual == expected
      end
      expect(mismatches).to be_empty, mismatches.first(5).join("\n")
    end

    it 'matches the Ruby CoreModel -> Markdown transform for every sealed hub vector' do
      fixture = File.expand_path(
        '../fixtures/markdown_from_core.json', __dir__
      )
      expected = JSON.parse(File.read(fixture))
      failures = expected.filter_map do |rel, want|
        core_json = File.read(File.join(md_hub_root, rel))
        actual = JSON.parse(Ceradoc::Native.md_from_core(core_json))
        rel unless actual == want
      end
      expect(failures).to be_empty, failures.first(5).join("\n")
    end

    it 'routes the default Markdown parse, serialize, and parse_to_core lanes through the native engine' do
      input = "# Title\n\nhello *world*\n"

      parsed = Ceradoc::Markdown.parse(input)
      expect(parsed.class).to eq(Ceradoc::Markdown::Document)
      expect(parsed.to_json).to eq(Ceradoc::Native.parse_markdown_model(input).to_json)
      expect(Ceradoc::Markdown.serialize(parsed)).to eq(
        Ceradoc::Markdown::Serializer.serialize(parsed, {})
      )

      core = Ceradoc::Markdown.parse_to_core(input)
      expect(core.class).to eq(Ceradoc::CoreModel::DocumentElement)
      expect(core.to_json).to eq(
        Ceradoc::Native.md_to_core_model(Ceradoc::Native.parse_markdown_model(input)).to_json
      )
    end
  end

  # The LaTeX, Selagraph, reStructuredText and CHAM bindings lanes
  # (ceradoc/ceradoc-rs#30, ceradoc/ceradoc-rs#31, ceradoc/ceradoc-rs#58): each
  # artifact carries a `model_bindings` table, so `Ceradoc::Native::Engine`
  # accepts it and
  # produces the same wire JSON the Ruby `Ceradoc::Latex.parse` /
  # `Ceradoc::Selagraph.parse` / `Ceradoc::Rst.parse` lanes seal into the
  # vectors.
  {
    'latex' => [
      Ceradoc::Latex::Parser::ARTIFACT_PATH,
      Ceradoc::Latex::Model::Document,
      27
    ],
    'selagraph' => [
      Ceradoc::Selagraph::Parser::ARTIFACT_PATH,
      Ceradoc::Selagraph::Model::Document,
      28
    ],
    'rst' => [
      Ceradoc::Rst::Parser::ARTIFACT_PATH,
      Ceradoc::Rst::Model::Document,
      38
    ],
    'cham' => [
      Ceradoc::Cham::Parser::ARTIFACT_PATH,
      Ceradoc::Cham::Model::Document,
      20
    ]
  }.each do |label, (artifact_path, model_class, vector_count)|
    describe "the #{label} bindings lane" do
      let(:artifact) { File.read(artifact_path) }

      let(:lane_vectors) do
        File.expand_path("../../../roundtrip/vectors/#{label}/format-model", __dir__)
      end

      # No divergence list: the last one was the PSV table row a `//` note
      # used to swallow on the Ruby PARG lane (ceradoc/ceradoc-ruby#669), and
      # it retired when `table_rows` gave the note its own row-loop item, so
      # the two engines read the rule the same way. Every vector in the lane
      # is compared hard below — never reintroduce an exclusion to make CI
      # green.

      # Sealed hub vectors whose end-to-end bytes the Rust lane does not
      # reproduce, each with the issue that tracks it. Compared hard by the
      # ratchet below; the ratchet fails when a listed vector starts
      # agreeing, so this list can only shrink. Never add an entry to make
      # CI green.
      let(:hub_divergences) { [] }

      it 'carries a model_bindings table the engine accepts' do
        table = JSON.parse(artifact).fetch('model_bindings')
        expect(table.fetch('version')).to eq('1.2')
        expect(table.fetch('rules')).not_to be_empty

        # The engine rejected both artifacts before this table existed:
        # "artifact carries no model_bindings table".
        with_engine(artifact) { |engine| expect(engine.handle).to be_a(Integer) }
      end

      # The parse (format-model) lane, compared only when the manifest
      # declares it native (ceradoc-rs#40 gave RST its bindings table,
      # #675 LaTeX and Selagraph theirs).
      if native_layer.call(label, 'format-model')
        compared_lanes << "format-model/#{label}"

        it "matches every sealed #{label} format-model vector" do
          files = vector_files(lane_vectors)
          expect(files.size).to eq(vector_count)

          with_engine(artifact) do |engine|
            failures = files.filter_map do |json_path|
              input = File.read(json_path.sub(/\.json\z/, '.input'))
              expected = JSON.parse(File.read(json_path))
              actual = JSON.parse(engine.parse_document(input))
              vector_rel(json_path, lane_vectors) unless actual == expected
            end

            expect(failures).to be_empty, failures.first(5).join("\n")
          end
        end

        it "materializes the #{label} wire through the generated lutaml loader" do
          files = vector_files(lane_vectors)
          serializer = Ceradoc.const_get(label.capitalize)

          with_engine(artifact) do |engine|
            failures = files.filter_map do |json_path|
              input = File.read(json_path.sub(/\.json\z/, '.input'))
              expected = Ceradoc::Native::Materializer.from_json(label, File.read(json_path))
              actual = engine.parse_document(input, model_class)
              next "#{json_path}: loaded as #{actual.class}" unless actual.is_a?(model_class)

              rel = vector_rel(json_path, lane_vectors)
              rel unless serializer.serialize(actual) == serializer.serialize(expected)
            end

            expect(failures).to be_empty, failures.first(5).join("\n")
          end
        end
      else
        it "reports the #{label} format-model layer as not covered" do
          skip not_covered.call(label, 'format-model')
        end
      end

      # The hub lanes (CoreModel transform + serializer) exist in Rust for
      # LaTeX and Selagraph (ceradoc-rs#41) and for reStructuredText
      # (ceradoc-rs#42). Adding a lane is adding a row here AND declaring
      # it in the manifest's `native_reach`: the row says the engine has
      # the surface, the manifest says this repository pins it.
      hub_lane = HUB_LANES[label]

      unless hub_lane && native_layer.call(label, 'hub')
        it "reports the #{label} hub layer as not covered" do
          skip not_covered.call(label, 'hub')
        end

        next
      end

      compared_lanes << "hub/#{label}"

      hub_root = File.expand_path("../../../roundtrip/vectors/#{label}/hub", __dir__)
      hub_count = hub_lane.fetch(:vectors)
      hub_serializer = Object.const_get(hub_lane.fetch(:serializer))

      # The lane's engine surface, read from the row so the examples below
      # read the same for every lane.
      lane_parse_to_core = hub_lane.fetch(:parse_to_core)
      lane_serialize_core = hub_lane.fetch(:serialize_core)
      lane_to_text = hub_lane.fetch(:to_text)

      it "matches the Ruby #{label} -> CoreModel transform for every sealed hub vector" do
        files = vector_files(hub_root)
        expect(files.size).to eq(hub_count)

        with_engine(artifact) do |engine|
          failures = files.filter_map do |json_path|
            rel = vector_rel(json_path, hub_root)

            expected = JSON.parse(File.read(json_path))
            actual = JSON.parse(
              lane_parse_to_core.call(engine, File.read(json_path.sub(/\.json\z/, '.input')))
            )
            "#{rel} at #{first_json_difference(actual, expected)}" unless actual == expected
          end

          expect(failures).to be_empty, failures.first(5).join("\n")
        end
      end

      it "serializes the #{label} hub vectors identically to Ruby" do
        files = vector_files(hub_root)
        expect(files.size).to eq(hub_count)

        with_engine(artifact) do |engine|
          failures = files.filter_map do |json_path|
            rel = vector_rel(json_path, hub_root)
            core = Ceradoc::Native::Materializer.from_json('core', File.read(json_path))
            expected = hub_serializer.serialize(core)
            actual = lane_serialize_core.call(engine, core.to_json)
            next if actual == expected

            "#{rel}: #{first_byte_difference(actual, expected)}"
          end

          expect(failures).to be_empty, failures.first(5).join("\n")
        end
      end

      it "round-trips #{label} text to the sealed canonical bytes" do
        files = vector_files(hub_root)
        compared = files.reject do |path|
          rel = vector_rel(path, hub_root)
          hub_divergences.include?(rel)
        end

        with_engine(artifact) do |engine|
          failures = compared.filter_map do |json_path|
            rel = vector_rel(json_path, hub_root)
            expected = hub_serializer.serialize(
              Ceradoc::Native::Materializer.from_json('core', File.read(json_path))
            )
            actual = lane_to_text.call(engine, File.read(json_path.sub(/\.json\z/, '.input')))
            next if actual == expected

            "#{rel}: #{first_byte_difference(actual, expected)}"
          end

          expect(failures).to be_empty, failures.first(5).join("\n")
        end
      end

      # The ratchet: a listed divergence that starts agreeing fails here, so
      # the list can only shrink.
      it 'hub divergences still diverge, so the list can only shrink' do
        with_engine(artifact) do |engine|
          hub_divergences.each do |rel|
            json_path = File.join(hub_root, "#{rel}.json")
            expected = hub_serializer.serialize(
              Ceradoc::Native::Materializer.from_json('core', File.read(json_path))
            )
            actual = lane_to_text.call(engine, File.read(json_path.sub(/\.json\z/, '.input')))
            expect(actual).not_to eq(expected), "#{rel} now agrees: retire it"
          end
        end
      end
    end
  end

  # The HTML hub lane (ceradoc/ceradoc-rs#31): HTML has no PARG artifact —
  # the engine parses through moxml-rs + leptris-rs straight to the CoreModel
  # hub (`parse_html_to_core`), so there is a hub lane and no format-model
  # layer. The sealed html hub vectors are compared against the native parse;
  # the serializer side (`core_to_html`) is exercised over the sealed model.
  describe 'the html hub lane' do
    html_hub_root = File.expand_path('../../../roundtrip/vectors/html/hub', __dir__)

    if native_layer.call('html', 'hub')
      compared_lanes << 'hub/html'

      if windows_host
        it 'skips the html hub lane on Windows' do
          skip 'the engine compiles the HTML layer out on Windows'
        end
      else
        it 'matches every sealed html hub vector' do
          files = vector_files(html_hub_root)
          expect(files.size).to be >= 1

          with_engine(artifact) do |engine|
            failures = files.filter_map do |json_path|
              rel = vector_rel(json_path, html_hub_root)
              input = File.read(json_path.sub(/\.json\z/, '.input'))
              expected = JSON.parse(File.read(json_path))
              actual = JSON.parse(engine.parse_html_to_core(input))
              "#{rel} at #{first_json_difference(actual, expected)}" unless actual == expected
            end

            expect(failures).to be_empty, failures.first(5).join("\n")
          end
        end

        it 'serializes the sealed html hub CoreModel to HTML through the moxml lane' do
          files = vector_files(html_hub_root)

          with_engine(artifact) do |engine|
            files.each do |json_path|
              html = engine.core_to_html(File.read(json_path))
              expect(html).to include('<html').or include('<p>')
            end
          end
        end
      end
    else
      it 'reports the html hub layer as not covered' do
        skip not_covered.call('html', 'hub')
      end
    end
  end

  # The Mirror serializer lane (ceradoc/ceradoc-rs#31): the engine projects
  # the CoreModel hub to the ProseMirror-compatible Mirror node tree. Each
  # sealed mirror vector pins CoreModel -> Mirror for a source-format corpus
  # case; the lane parses the input to the hub with the native lane, then
  # projects it with `core_to_mirror`.
  describe 'the mirror lanes' do
    %w[asciidoc markdown html].each do |format|
      mirror_root = File.expand_path("../../../roundtrip/vectors/#{format}/mirror", __dir__)

      unless native_layer.call(format, 'mirror')
        it "reports the #{format} mirror layer as not covered" do
          skip not_covered.call(format, 'mirror')
        end

        next
      end

      compared_lanes << "mirror/#{format}"

      if format == 'html' && windows_host
        it 'skips the html mirror lane on Windows' do
          skip 'the engine compiles the HTML layer out on Windows'
        end

        next
      end

      it "matches every sealed #{format} mirror vector" do
        files = vector_files(mirror_root)
        expect(files.size).to be >= 1

        with_engine(artifact) do |engine|
          failures = files.filter_map do |json_path|
            rel = vector_rel(json_path, mirror_root)
            input = File.read(json_path.sub(/\.json\z/, '.input'))
            expected = JSON.parse(File.read(json_path))
            core_json = case format
                        when 'asciidoc' then engine.parse_to_core(input)
                        when 'markdown'
                          Ceradoc::Native.md_to_core(Ceradoc::Native.parse_markdown(input))
                        when 'html' then engine.parse_html_to_core(input)
                        end
            actual = JSON.parse(engine.core_to_mirror(core_json))
            "#{rel} at #{first_json_difference(actual, expected)}" unless actual == expected
          end

          expect(failures).to be_empty, failures.first(5).join("\n")
        end
      end
    end
  end

  # The ODT and DOCX container hub lanes (ceradoc/ceradoc-rs#57): package
  # bytes in, CoreModel JSON out; DOCX also CoreModel JSON in, package
  # bytes out. Neither has a `.parg` format-model grammar.
  CONTAINER_HUB_LANES.each do |label, lane|
    describe "the #{label} container hub lane" do
      it "reports the #{label} format-model layer as not covered" do
        skip not_covered.call(label, 'format-model')
      end

      unless native_layer.call(label, 'hub')
        it "reports the #{label} hub layer as not covered" do
          skip not_covered.call(label, 'hub')
        end

        next
      end

      compared_lanes << "hub/#{label}"

      hub_root = File.expand_path("../../../roundtrip/vectors/#{label}/hub", __dir__)
      hub_count = lane.fetch(:vectors)
      lane_parse_to_core = lane.fetch(:parse_to_core)

      it "matches the Ruby #{label} -> CoreModel transform for every sealed hub vector" do
        files = vector_files(hub_root)
        expect(files.size).to eq(hub_count)

        with_engine(artifact) do |engine|
          failures = files.filter_map do |json_path|
            rel = vector_rel(json_path, hub_root)

            expected = JSON.parse(File.read(json_path))
            input = File.binread(json_path.sub(/\.json\z/, '.input'))
            actual = JSON.parse(lane_parse_to_core.call(engine, input))
            "#{rel} at #{first_json_difference(actual, expected)}" unless actual == expected
          end

          expect(failures).to be_empty, failures.first(5).join("\n")
        end
      end

      if label == 'docx'
        lane_serialize_core = lane.fetch(:serialize_core)

        it 'serializes the DOCX hub vectors to packages that reparse to the Ruby lane CoreModel' do
          files = vector_files(hub_root)
          expect(files.size).to eq(hub_count)

          with_engine(artifact) do |engine|
            failures = files.filter_map do |json_path|
              rel = vector_rel(json_path, hub_root)
              sealed_json = File.read(json_path)
              package = lane_serialize_core.call(engine, sealed_json)
              next "#{rel}: serialized package is not a ZIP" unless package.start_with?("PK\x03\x04".b)

              actual = JSON.parse(engine.parse_docx_to_core(package))
              core = Ceradoc::Native::Materializer.from_json('core', sealed_json)
              expected = JSON.parse(
                Ceradoc::Docx.parse_to_core(Ceradoc::Docx.serialize(core)).to_json
              )
              "#{rel} at #{first_json_difference(actual, expected)}" unless actual == expected
            end

            expect(failures).to be_empty, failures.first(5).join("\n")
          end
        end
      end
    end
  end
end
