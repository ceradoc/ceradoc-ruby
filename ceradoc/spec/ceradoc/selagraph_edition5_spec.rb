# frozen_string_literal: true

require 'spec_helper'

# Selagraph 1 edition 5 model fill-in constructs (ceradoc-ruby#781): map-valued
# fields (`key: { … }`), typed brace inline nodes (`{ type: … | … }`) and
# typed brace blocks (`{ type: … }`). Each parses into a typed model node,
# round-trips through the format model and the CoreModel hub, and never lands
# in the CoreModel as an interpolation or a stray pass block.
RSpec.describe 'Selagraph edition 5 model fill-in constructs' do
  let(:fixture_dir) { File.expand_path('../fixtures/selagraph', __dir__) }
  let(:rice) { File.read(File.join(fixture_dir, 'rice.sel')) }

  def parse(source)
    Ceradoc::Selagraph.parse(source)
  end

  def serialize(model)
    Ceradoc::Selagraph::Serializer.serialize(model)
  end

  def to_core(source)
    Ceradoc::Selagraph::Transform::ToCoreModel.transform(parse(source))
  end

  def hub(source)
    core = to_core(source)
    serialize(Ceradoc::Selagraph::Transform::FromCoreModel.transform(core))
  end

  def walk(node, out = [])
    return out if node.nil?
    return node.each { |child| walk(child, out) } && out if node.is_a?(Array)
    return out unless node.is_a?(Ceradoc::CoreModel::Base)

    out << node
    node.class.attributes.each_key do |name|
      value = node.public_send(name)
      walk(value, out) if value.is_a?(Array) || value.is_a?(Ceradoc::CoreModel::Base)
    end
    out
  end

  describe 'a map-valued field' do
    let(:source) do
      <<~SEL
        bibdata {
          title: {
            en: Rice
            fr: Riz
          }
          docnumber: 17301
        }
      SEL
    end
    let(:bibdata) { parse(source).blocks.first }

    it 'nests the map entries while keeping the following fields in the block' do
      expect(bibdata).to be_a(Ceradoc::Selagraph::Model::ModuleConfig)
      expect(bibdata.entries.map(&:key)).to eq(%w[title docnumber])

      title = bibdata.entries.first
      expect(title.map_value).to be(true)
      expect(title.value).to be_nil
      expect(title.entries.map { |entry| [entry.key, entry.value] })
        .to eq([%w[en Rice], %w[fr Riz]])
      expect(bibdata.entries.last.value).to eq('17301')
    end

    it 'serializes the map spelling with its colon' do
      expect(serialize(parse(source))).to eq(source)
    end

    it 'keeps every field in the bibdata block through the hub' do
      core = to_core(source)
      attributes = Array(core.element_attributes).map { |attribute| [attribute.name, attribute.value] }

      expect(attributes).to include(['config.bibdata.title.en', 'Rice'],
                                    ['config.bibdata.title.fr', 'Riz'],
                                    ['config.bibdata.docnumber', '17301'])
      expect(core.children).to be_empty
    end

    it 'reads the edition 5 bibdata map without spilling its fields to the body' do
      core = Ceradoc.parse(rice, format: :selagraph)
      attributes = Array(core.element_attributes).map { |attribute| [attribute.name, attribute.value] }
      names = attributes.map(&:first)

      expect(names).to include('config.bibdata.title.en', 'config.bibdata.title.fr',
                               'config.bibdata.docnumber', 'config.bibdata.edition',
                               'config.bibdata.date', 'config.bibdata.language',
                               'config.bibdata.script', 'config.bibdata.status.stage',
                               'config.bibdata.copyright.from')
      expect(core.children.grep(Ceradoc::CoreModel::PassBlock).map(&:content))
        .not_to include(a_string_matching(/docnumber: 17301|title: \{/))
    end
  end

  describe 'a typed brace inline node' do
    let(:source) do
      <<~SEL
        The mass fraction { type: math.formula, surface: asciimath | w_max } is noted\
        { type: footnote, id: defectsmass | The { type: math.formula, surface: asciimath | t_90 } note. } and reused\
        { type: footnote, reuse: defectsmass | }.
      SEL
    end
    let(:paragraph) { parse(source).blocks.first }
    let(:typed_nodes) { paragraph.inlines.grep(Ceradoc::Selagraph::Model::TypedNode) }

    it 'parses the nodes as typed nodes, not interpolations' do
      expect(paragraph.inlines.grep(Ceradoc::Selagraph::Model::Interpolation)).to be_empty
      expect(typed_nodes.map(&:type_name)).to eq(%w[math.formula footnote footnote])
      expect(typed_nodes.first.fields.map { |field| [field.name, field.value] })
        .to eq([%w[surface asciimath]])
      expect(typed_nodes.first.content).to eq('w_max')

      footnote = typed_nodes[1]
      expect(footnote.fields.map { |field| [field.name, field.value] })
        .to eq([%w[id defectsmass]])
      expect(footnote.content).to include('The { type: math.formula, surface: asciimath | t_90 } note.')
      expect(footnote.inlines.grep(Ceradoc::Selagraph::Model::TypedNode).map(&:type_name))
        .to eq(['math.formula'])

      reuse = typed_nodes.last
      expect(reuse.fields.map { |field| [field.name, field.value] })
        .to eq([%w[reuse defectsmass]])
      expect(reuse.content).to eq('')
    end

    it 'round-trips through the format model byte-for-byte' do
      expect(serialize(parse(source))).to eq(source)
    end

    it 'keeps math formula braces as raw math, not interpolations' do
      source = "Aperture { type: math.formula, surface: asciimath | {:(+0.02),(0):} } mm.\n"

      paragraph = parse(source).blocks.first
      node = paragraph.inlines.grep(Ceradoc::Selagraph::Model::TypedNode).first

      expect(node.content).to eq('{:(+0.02),(0):}')
      expect(node.inlines).to be_empty
      expect(paragraph.inlines.grep(Ceradoc::Selagraph::Model::Interpolation)).to be_empty
      expect(serialize(parse(source))).to eq(source)
    end

    it 'lifts to the semantic CoreModel inline elements' do
      nodes = walk(to_core(source).children)

      expect(nodes.grep(Ceradoc::CoreModel::StemElement).map { |stem| [stem.content, stem.stem_type] })
        .to eq([%w[w_max asciimath], %w[t_90 asciimath]])
      footnotes = nodes.grep(Ceradoc::CoreModel::FootnoteElement)
      expect(footnotes.map { |note| [note.target, note.content] })
        .to eq([['defectsmass', 'The t_90 note.']])
      expect(footnotes.first.children.grep(Ceradoc::CoreModel::StemElement).map(&:content))
        .to eq(['t_90'])
      expect(nodes.grep(Ceradoc::CoreModel::FootnoteReference).map(&:id))
        .to eq(['defectsmass'])
      expect(nodes.grep(Ceradoc::CoreModel::SpanElement)).to be_empty
    end

    it 'survives the hub with the typed brace spelling' do
      expect(hub(source)).to eq(source)
    end
  end

  describe 'a typed brace block' do
    let(:admonition) do
      <<~SEL
        {
        type: admonition
        kind: note

        A note with { type: footnote | a footnote }.
        }
      SEL
    end

    it 'parses the block fields and its body run' do
      block = parse(admonition).blocks.first

      expect(block).to be_a(Ceradoc::Selagraph::Model::TypedBlock)
      expect(block.type_name).to eq('admonition')
      expect(block.entries.map { |entry| [entry.key, entry.value] }).to eq([%w[kind note]])
      expect(block.body.map { |item| item.is_a?(Ceradoc::Selagraph::Model::Text) ? item.text : item.class })
        .to eq(['', 'A note with { type: footnote | a footnote }.'])
      expect(serialize(parse(admonition))).to eq(admonition)
    end

    it 'reads the one-line typed block spelling' do
      source = "{ type: image, path: \"rice_images/rice_image1.png\" }\n"
      block = parse(source).blocks.first

      expect(block).to be_a(Ceradoc::Selagraph::Model::TypedBlock)
      expect(block.type_name).to eq('image')
      expect(block.entries.map { |entry| [entry.key, entry.value] })
        .to eq([['path', '"rice_images/rice_image1.png"']])
      expect(block.body).to be_empty
    end

    it 'carries the type, entries and body run through the CoreModel hub' do
      core_block = to_core(admonition).children.first

      expect(core_block).to be_a(Ceradoc::CoreModel::TypedBlock)
      expect(core_block.type_name).to eq('admonition')
      expect(core_block.entries.map { |entry| [entry.key, entry.value] }).to eq([%w[kind note]])
      expect(core_block.body.map(&:class)).to eq(
        [Ceradoc::CoreModel::TypedLine, Ceradoc::CoreModel::TypedLine]
      )
      expect(core_block.body.map(&:text)).to eq(['', 'A note with { type: footnote | a footnote }.'])
      expect(hub(admonition)).to eq(admonition)
    end

    it 'parses nested typed blocks and groups of the edition 5 corpus' do
      doc = parse(rice)
      blocks = []
      walk_model(doc.blocks, blocks)
      typed = blocks.grep(Ceradoc::Selagraph::Model::TypedBlock)
      types = typed.map(&:type_name).tally

      expect(types).to include('admonition' => be >= 1,
                               'table' => 2,
                               'figure' => be >= 4,
                               'definition' => be >= 1,
                               'glossarist.concept' => 15,
                               'relaton.bibliographic-item' => be >= 16,
                               'math.formula' => be >= 1,
                               'quote' => 1,
                               'code' => 1,
                               'annotation.change' => 1,
                               'address' => 1)

      concept = typed.find { |block| block.type_name == 'glossarist.concept' }
      expect(concept.entries.count { |entry| entry.key == 'designations' }).to eq(3)
      definition = concept.entries.find { |entry| entry.key == 'definition' }
      expect(definition.entries.map { |entry| [entry.key, entry.value] })
        .to eq([['content', 'rice retaining its husk after threshing']])
      sources = concept.entries.find { |entry| entry.key == 'sources' }
      expect(sources.entries.first.entries.map { |entry| [entry.key, entry.value] })
        .to eq([['ref', '#iso7301'], ['locality', '"3.1"']])

      table = typed.find { |block| block.type_name == 'table' }
      rows = table.body.map(&:text).reject(&:empty?)
      expect(rows.size).to eq(19)
      expect(rows.first).to start_with('| Defect |')

      figure = typed.find { |block| block.type_name == 'figure' && block.entries.any? { |entry| entry.value == 'figureC-2' } }
      expect(figure.body.grep(Ceradoc::Selagraph::Model::TypedBlock).map(&:type_name)).to eq(%w[figure figure figure])
    end
  end

  describe 'the edition 5 corpus' do
    it 'round-trips parse, serialize and re-parse to a fixed point' do
      first = serialize(parse(rice))
      second = serialize(parse(first))

      expect(second).to eq(first)
    end

    it 'round-trips the CoreModel hub to a fixed point' do
      core = Ceradoc.parse(rice, format: :selagraph)
      first = Ceradoc.serialize(core, to: :selagraph)
      core2 = Ceradoc.parse(first, format: :selagraph)
      second = Ceradoc.serialize(core2, to: :selagraph)

      expect(second).to eq(first)
    end

    it 'lifts every typed inline node to a CoreModel element, never a raw interpolation' do
      core = Ceradoc.parse(rice, format: :selagraph)
      nodes = walk(core.children)

      expect(nodes.grep(Ceradoc::CoreModel::StemElement).size).to be >= 5
      expect(nodes.grep(Ceradoc::CoreModel::FootnoteElement).size).to be >= 2
      spans = nodes.grep(Ceradoc::CoreModel::SpanElement)
      expect(spans.map(&:content)).not_to include(a_string_matching(/\Atype:\s/))
    end
  end

  def walk_model(nodes, out)
    Array(nodes).each do |node|
      next unless node.is_a?(Ceradoc::Selagraph::Model::Base)

      out << node
      node.class.attributes.each_key do |name|
        value = node.public_send(name)
        walk_model(value, out) if value.is_a?(Array)
        out << value if value.is_a?(Ceradoc::Selagraph::Model::Base) && !value.is_a?(Ceradoc::Selagraph::Model::Text)
      end
    end
  end
end
