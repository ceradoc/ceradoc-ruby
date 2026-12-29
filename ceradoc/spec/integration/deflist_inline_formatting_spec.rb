# frozen_string_literal: true

require 'spec_helper'

# Regression for BUG-deflist-backtick-still-stripped.md.
#
# Commit 9e77ff7 partially fixed backtick preservation in definition
# list items, but only when the TERM had backtick formatting. When
# the term was plain text (especially with spaces), inline formatting
# in the definition was still being stripped.
#
# Root cause: the Markdown transformer used the flattened `item.definitions`
# string array, losing typed inline elements (MonospaceElement, etc.).
# Fix: thread `term_children` and `definition_children` through the
# Markdown DefinitionItem/DefinitionTerm models and render them via
# `ctx.serialize_inline_join`.
RSpec.describe 'Definition list inline formatting', type: :integration do
  let(:source) do
    <<~ADOC
      Symbols and abbreviated terms:: `<div class="Symbols">` contents
    ADOC
  end

  it 'preserves backticks in definition when term has no formatting' do
    md = Ceradoc.serialize(
      Ceradoc.parse(source, format: :asciidoc),
      to: :markdown, markdown_flavor: :vitepress
    )
    expect(md).to include('`<div class="Symbols">`')
    expect(md).to include('Symbols and abbreviated terms')
  end

  it 'preserves backticks in both term and definition' do
    source = "`Symbols`:: `<div class=\"Symbols\">` contents\n"
    md = Ceradoc.serialize(
      Ceradoc.parse(source, format: :asciidoc),
      to: :markdown, markdown_flavor: :vitepress
    )
    expect(md).to include('`Symbols`')
    expect(md).to include('`<div class="Symbols">`')
  end

  it 'preserves bold term and italic definition' do
    source = "*Bold Term*:: _italic definition_\n"
    md = Ceradoc.serialize(
      Ceradoc.parse(source, format: :asciidoc),
      to: :markdown, markdown_flavor: :vitepress
    )
    expect(md).to include('**Bold Term**')
    expect(md).to include('*italic definition*')
  end

  it 'renders plain text definitions unchanged' do
    source = "Term:: plain text definition\n"
    md = Ceradoc.serialize(
      Ceradoc.parse(source, format: :asciidoc),
      to: :markdown, markdown_flavor: :vitepress
    )
    expect(md).to include('Term')
    expect(md).to include(': plain text definition')
  end

  it 'CoreModel preserves typed definition_children' do
    core = Ceradoc.parse(source, format: :asciidoc)
    item = core.children.first.items.first
    expect(item.definition_children).not_to be_empty
    expect(item.definition_children.first).to be_a(Ceradoc::CoreModel::MonospaceElement)
  end
end

# The default-options lane (#699). Every example above serializes with
# `markdown_flavor:`, which takes the Ruby serializer path. With no options
# the Markdown model is built for the shared engine instead, and that step
# must run the same CoreModel -> Markdown model transform: the rich
# definition children are not lutaml attributes, so they only reach the
# Markdown model through FromCoreModel's restoration pass. Skipping it
# serialized the flattened plain strings and dropped the inline marks.
RSpec.describe 'Definition list inline formatting on the default lane', type: :integration do
  let(:source) do
    <<~ADOC
      [horizontal]
      `message`:: **String** - Error message
    ADOC
  end

  let(:core) { Ceradoc.parse(source, format: :asciidoc) }

  it 'keeps the inline marks of the term and the definition' do
    expect(Ceradoc.serialize(core, to: :markdown)).to eq(
      "`message`\n: **String** - Error message\n\n{:positional=\"horizontal\"}"
    )
  end

  it 'carries the typed inline nodes into the Markdown model' do
    term = Ceradoc::Markdown::Transform::FromCoreModel.transform(core).blocks.first.items.first
    expect(term.text_children).to contain_exactly(a_kind_of(Ceradoc::Markdown::Code))
    expect(term.definitions.first.inline_content.first).to be_a(Ceradoc::Markdown::Strong)
  end

  it 'serializes the same bytes as the engine bytes-in/bytes-out lane' do
    skip 'ceradoc native fast path disabled or not built' if ENV['CERADOC_NATIVE'] == '0' || !Ceradoc::Native.available?

    engine = Ceradoc::Native.convert(source, from: :asciidoc, to: :markdown)
    expect(Ceradoc.serialize(core, to: :markdown)).to eq(engine)
  end
end

# Terms that share one definition (`term1::` / `term2::` / one `<dd>`) reach
# the Markdown model as one DefinitionTerm per term, while the CoreModel item
# carries a single rich term form — `term_children`, which describes the
# primary term. The restoration pass copied that one form onto every expanded
# term, so all of them serialized as the first: `term2` came out as `term1`.
# The engine lane keeps each term's own text, and so must this lane. (The
# parse-level split that puts a second term on one line at all is #703.)
RSpec.describe 'Definition list terms sharing one definition', type: :integration do
  let(:source) { "`term1`::\nterm2::\nshared definition\n" }
  let(:core) { Ceradoc.parse(source, format: :asciidoc) }

  it 'gives the rich term form to the term it describes' do
    terms = Ceradoc::Markdown::Transform::FromCoreModel.transform(core).blocks.first.items

    expect(terms.map(&:text)).to eq(%w[term1 term2])
    expect(terms.first.text_children).to contain_exactly(a_kind_of(Ceradoc::Markdown::Code))
    expect(terms.last.text_children).to be_empty
  end

  it 'serializes every term with its own text' do
    expect(Ceradoc.serialize(core, to: :markdown))
      .to eq("`term1`\n: shared definition\n\nterm2\n: shared definition")
  end

  it 'reads back as the same terms' do
    markdown = Ceradoc.serialize(core, to: :markdown)
    reparsed = Ceradoc.parse(markdown, format: :markdown)

    terms = reparsed.children.first.items.flat_map(&:terms).map { |t| t.delete('`') }
    expect(terms).to eq(core.children.first.items.flat_map(&:terms))
  end

  it 'serializes the same bytes as the engine bytes-in/bytes-out lane' do
    skip 'ceradoc native fast path disabled or not built' if ENV['CERADOC_NATIVE'] == '0' || !Ceradoc::Native.available?

    engine = Ceradoc::Native.convert(source, from: :asciidoc, to: :markdown)
    expect(Ceradoc.serialize(core, to: :markdown)).to eq(engine)
  end
end

# A literal star that follows a strong looks like part of its closing
# delimiter run: `**Ceradoc***` reads as one run of three, and a reader then
# folds the star into an emphasis wrapping the strong. The Ruby lanes escape
# it (Serializer::Escaping.escape_boundary_stars) and the bytes read back as
# the text they came from. The engine's bytes-in/bytes-out lane still emits
# the bare run (#705), so these examples pin this lane, not engine parity.
RSpec.describe 'A literal star after a strong', type: :integration do
  let(:source) { "*Coridoc has been renamed **Ceradoc*** (2026-11-25).\n" }
  let(:core) { Ceradoc.parse(source, format: :asciidoc) }

  it 'escapes the star so the strong cannot absorb it' do
    expect(Ceradoc.serialize(core, to: :markdown))
      .to eq('*Coridoc has been renamed **Ceradoc**\\* (2026-11-25).')
  end

  it 'reads back as the same inline content' do
    reparsed = Ceradoc.parse(Ceradoc.serialize(core, to: :markdown), format: :markdown)

    expect(inline_runs(reparsed.children.first)).to eq(inline_runs(core.children.first))
    expect(inline_runs(core.children.first)).to eq([
                                                     ['TextContent', '*Coridoc has been renamed '],
                                                     ['BoldElement', 'Ceradoc'],
                                                     ['TextContent', '* (2026-11-25).']
                                                   ])
  end

  # Adjacent text runs of one paragraph, merged: a reader may split a text run
  # where the source had one, and that is not a content difference.
  def inline_runs(paragraph)
    runs = []
    Array(paragraph.children).each do |child|
      text = child.respond_to?(:text) ? child.text : child.content
      if child.is_a?(Ceradoc::CoreModel::TextContent) && runs.last&.first == 'TextContent'
        runs.last[1] << text
      else
        runs << [child.class.name.split('::').last, +text.to_s]
      end
    end
    runs
  end
end
