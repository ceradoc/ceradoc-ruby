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
    expect(Ceradoc.serialize(core, to: :markdown)).to eq("`message`\n: **String** - Error message")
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
