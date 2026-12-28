# frozen_string_literal: true

# The AsciiDoc format model the from-Core transform builds has to be a model
# the generated lutaml mappings can serialize and load back (#736). Every
# child it carries must be a typed instance — or a scalar its attribute's
# polymorphic list declares — never a bare object the declaration does not
# admit: a gap there makes to_json raise Lutaml::Model::IncorrectModelError
# instead of serializing, and the model stops being usable as the input to
# the AsciiDoc serializer. Checked over the sealed hub corpus so a future
# declaration gap fails here instead of hiding until a fixture refresh
# throws.
#
# Skipped when the extension is not built; REQUIRE_NATIVE=1 turns the skip
# into a hard failure (used by the dedicated native CI lane).
RSpec.describe 'AsciiDoc from-CoreModel model serialization' do
  hub_root = File.expand_path(
    '../../../roundtrip/vectors/asciidoc/hub', __dir__
  )

  around do |example|
    if Ceradoc::Native.available?
      example.run
    elsif ENV['REQUIRE_NATIVE'] == '1'
      raise 'ceradoc native extension missing but REQUIRE_NATIVE=1'
    else
      skip 'ceradoc native extension not built'
    end
  end

  # The sealed hub vectors whose from-Core model raised
  # Lutaml::Model::IncorrectModelError before #736. Each one holds a table:
  # the from-Core wire carries a plain cell run as a bare string, which
  # TableCell.content did not declare.
  previously_raising = %w[
    README.adoc
    adversarial/table-colspan
    ceradoc-plugin-kotoshu/spec/fixtures/sample.adoc
    docs/_pages/transformation.adoc
    docs/_references/feature-matrix.adoc
    docs/_references/fidelity-report.adoc
    docs/_references/formatting-linting.adoc
    docs/_references/fuzzing.adoc
    docs/_references/limitations.adoc
    docs/_references/lsp.adoc
    docs/_references/markdown-serialization-spec.adoc
    docs/_references/model-bindings.adoc
    docs/_references/output-formats.adoc
    docs/_references/parity-vectors.adoc
    docs/_references/performance.adoc
    docs/_references/semantic-diff.adoc
    edge/table
    examples/documents/technical_documentation.adoc
    roundtrip/corpus/iso/rice2023/body/body-fr.adoc
    roundtrip/corpus/iso/rice2023/sections-en/04-specifications.adoc
    roundtrip/corpus/iso/rice2023/sections-en/ad-annex-d.adoc
    roundtrip/corpus/iso/rice2023/sections-fr/04-specifications.adoc
    roundtrip/corpus/iso/rice2023/sections-fr/ad-annex-d.adoc
  ].freeze

  # The from-Core AsciiDoc model of one sealed hub vector.
  def from_core_model(hub_root, rel)
    input = File.read(File.join(hub_root, "#{rel}.input"), encoding: 'UTF-8')
    core = Ceradoc.parse(input, format: :asciidoc)

    Ceradoc::AsciiDoc::Transform::FromCoreModel.transform(core)
  end

  it 'serializes and reloads the model of every sealed hub vector' do
    files = Dir.glob(File.join(hub_root, '**/*.json'))
    expect(files.size).to eq(124)

    failures = files.filter_map do |json_path|
      rel = json_path.delete_prefix("#{hub_root}/").delete_suffix('.json')
      model = from_core_model(hub_root, rel)
      reloaded = Ceradoc::AsciiDoc::Model::Document.from_json(model.to_json)
      rel unless reloaded == model
    end

    expect(failures).to be_empty, failures.first(5).join("\n")
  end

  describe 'a vector whose model raised before #736' do
    previously_raising.each do |rel|
      it "serializes #{rel}" do
        model = from_core_model(hub_root, rel)
        reloaded = Ceradoc::AsciiDoc::Model::Document.from_json(model.to_json)

        expect(reloaded).to be_a(Ceradoc::AsciiDoc::Model::Document)
        expect(reloaded).to eq(model)
      end
    end
  end
end
