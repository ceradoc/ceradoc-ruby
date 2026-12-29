# frozen_string_literal: true

require 'spec_helper'

# Round-trip mutation-fuzz findings ceradoc/ceradoc-ruby#719, #720, #721,
# #722, #723, #727 and #740 (plus the mid-line table cell spec #739 they
# exposed): `parse -> serialize -> parse` must yield the same CoreModel, in
# both serializer lanes — the engine lane and the pure-Ruby serializer — and
# the serialized AsciiDoc must read back the same way.
RSpec.describe 'AsciiDoc round-trip fuzz fixes (#719-#723, #727, #740)' do
  def parse(text)
    Ceradoc.parse(text, format: :asciidoc)
  end

  def ruby_lane(core)
    adoc = Ceradoc::AsciiDoc::Transform::FromCoreModel.transform(core)
    Ceradoc::AsciiDoc::Serializer.serialize(adoc)
  end

  def engine_lane(core)
    return nil unless Ceradoc::Native.available?

    Ceradoc::AsciiDoc.native_serialize_document(core, {})
  end

  # Both lanes agree on the serialized text, the text re-parses to the same
  # model, and serializing again reproduces the text.
  def expect_round_trip(text)
    core = parse(text)
    ruby = ruby_lane(core)
    engine = engine_lane(core)
    expect(ruby).to eq(engine) if engine
    [ruby, engine].compact.uniq.each do |serialized|
      reparsed = parse(serialized)
      diff = Ceradoc::Diff.compare(core, reparsed)
      expect(diff).not_to be_changed, "model changed across #{serialized.inspect}"
    end
    [core, ruby]
  end

  describe '#719 an unterminated delimited block closes at EOF' do
    it 'reads ==== to EOF as an example block' do
      core, text = expect_round_trip("====\ntext\n")

      expect(core.children.first).to be_a(Ceradoc::CoreModel::ExampleBlock)
      expect(core.children.first.content).to eq('text')
      expect(text).to include("====\ntext\n====\n")
    end

    it 'reads ---- to EOF as a source block' do
      core, = expect_round_trip("----\ntext\n")

      expect(core.children.first).to be_a(Ceradoc::CoreModel::SourceBlock)
    end

    it 'keeps a [source] attribute line and its listing' do
      core, = expect_round_trip("[source,ruby]\n----\nrequire 'ceradoc'\n")

      block = core.children.first
      expect(block).to be_a(Ceradoc::CoreModel::SourceBlock)
      expect(block.content).to include("require 'ceradoc'")
    end

    it 'reads an unterminated |=== table to EOF' do
      core, = expect_round_trip("|===\n|a |b\n")

      expect(core.children.first).to be_a(Ceradoc::CoreModel::Table)
    end

    it 'does not corrupt the last row of an unterminated table' do
      core, = expect_round_trip("|===\n|a |b\n\n|1 |2\n* |===\n")

      table = core.children.first
      expect(table).to be_a(Ceradoc::CoreModel::Table)
      cells = table.rows.flat_map { |row| row.cells.map(&:content) }
      expect(cells).to eq(['a', 'b', '1', "2\n*", '==='])
    end

    it 'reads the other fences to EOF as their blocks' do
      { "____\ntext\n" => Ceradoc::CoreModel::QuoteBlock,
        "....\ntext\n" => Ceradoc::CoreModel::LiteralBlock,
        "++++\ntext\n" => Ceradoc::CoreModel::PassBlock,
        "****\ntext\n" => Ceradoc::CoreModel::SidebarBlock,
        "--\ntext\n" => Ceradoc::CoreModel::OpenBlock }.each do |source, klass|
        core, = expect_round_trip(source)
        expect(core.children.first).to be_a(klass), source.inspect
      end
    end
  end

  describe '#720 a paragraph whose text starts with = stays a paragraph' do
    it 'escapes the leading = so it does not re-read as a section' do
      core, text = expect_round_trip("\\= text\n")

      expect(core.children.first).to be_a(Ceradoc::CoreModel::ParagraphBlock)
      expect(core.children.first.children.first.text).to eq('= text')
      expect(text).to eq('\\= text')
      expect(parse(text).children.first).to be_a(Ceradoc::CoreModel::ParagraphBlock)
    end

    it 'keeps an = run that follows other text unescaped' do
      _, text = expect_round_trip("text = more\n")

      expect(text).to eq('text = more')
    end
  end

  describe '#721 literal markup in a list item is escaped' do
    let(:source) { "- Not bold: \\*text\\* and \\_underline\\_ stay literal.\n" }

    it 'keeps the item text plain across the round trip' do
      core, text = expect_round_trip(source)

      item = core.children.first.items.first
      expect(item.children).to all(be_a(Ceradoc::CoreModel::TextContent))
      expect(item.children.first.text).to eq('Not bold: *text* and _underline_ stay literal.')
      expect(text).to include('\\*text\\*')
      expect(text).to include('\\_underline\\_')
    end
  end

  describe '#722 a list whose first item is deeper than the next' do
    it 'keeps the markers instead of flattening the list' do
      core, = expect_round_trip("** b\n* a\n*** c\n* d\n")

      items = core.children.flat_map { |block| block.items.map(&:marker) }
      expect(items).to include('**', '*', '***')
      expect(core.children.first.items.first.marker).to eq('**')
    end
  end

  describe '#723 a frontmatter block that is a bare YAML sequence' do
    let(:source) { "---\n    - https://github.com/ronaldtse\n---\n" }

    it 'keeps the empty FrontmatterBlock across the round trip' do
      core, text = expect_round_trip(source)

      expect(core.children.first).to be_a(Ceradoc::CoreModel::FrontmatterBlock)
      expect(text).to eq("---\n---\n\n")
      expect(parse(text).children.first).to be_a(Ceradoc::CoreModel::FrontmatterBlock)
    end

    it 'still writes a mapping block verbatim' do
      core, text = expect_round_trip("---\ntitle: T\n---\n\nText\n")

      expect(core.children.first).to be_a(Ceradoc::CoreModel::FrontmatterBlock)
      expect(text).to start_with("---\ntitle: T\n---\n")
    end
  end

  describe '#727 serializer defects' do
    it 'keeps the table column specification' do
      core, text = expect_round_trip("[cols=\"1,1,3\"]\n|===\n| a | b | c\n\n|===\n")

      table = core.children.first
      expect(table.cols).to eq(%w[1 1 3])
      expect(text).to include('[cols="1,1,3"]')
    end

    it 'reads a table whose |=== is followed by a blank line' do
      source = "[cols=\"1,1,3\"]\n|===\n\n| a\n| b\n| c\n\n|===\n"
      core, = expect_round_trip(source)

      expect(core.children.first).to be_a(Ceradoc::CoreModel::Table)
      expect(core.children.first.rows.flat_map { |row| row.cells.map(&:content) })
        .to eq(%w[a b c])
    end

    it 'reads a block header whose id, title and attributes are any order' do
      source = "[[t1]]\n.Title\n[cols=\"1,2\"]\n|===\n| a | b\n|===\n"
      core, = expect_round_trip(source)

      table = core.children.first
      expect(table.id).to eq('t1')
      expect(table.title).to eq('Title')
      expect(table.cols).to eq(%w[1 2])
    end

    it 'keeps a paragraph block title across a blank line' do
      core, = expect_round_trip(".Foreword\n\nThis document provides guidance.\n")

      paragraph = core.children.first
      expect(paragraph).to be_a(Ceradoc::CoreModel::ParagraphBlock)
      expect(paragraph.title).to eq('Foreword')
    end

    it 'does not repeat a bare URL as the link text' do
      _, text = expect_round_trip("See https://www.iso.org/standard/63534.html now\n")
      expect(text).to eq('See https://www.iso.org/standard/63534.html now')

      _, uri = expect_round_trip("span:uri[https://pdfa.org/archival-pdf/]\n")
      expect(uri).to eq('span:uri[https://pdfa.org/archival-pdf/]')
    end

    it 'keeps the bibliography anchor comma and its continuation lines' do
      source = "[bibliography]\n== Bibliography\n\n* [[[pdf-archival,1]]],\n" \
               "span:organization[PDF Association]\nspan:title[PDF/A information]\n"
      core, text = expect_round_trip(source)

      entry = core.children.first.entries.first
      expect(entry.anchor_name).to eq('pdf-archival')
      # `span:` is a Metanorma inline macro now (#754): the flattened ref_text
      # carries the rendered text and the children carry the typed span.
      expect(entry.ref_text).to include('PDF Association')
      expect(entry.ref_text).to include('PDF/A information')
      classes = entry.children.grep(Ceradoc::CoreModel::SpanElement)
                     .map { |span| span.element_attributes.first.value }
      expect(classes).to include('organization', 'title')
      expect(text).to include('* [[[pdf-archival,1]]], span:organization[PDF Association]')
      expect(text).to include('span:title[PDF/A information]')
    end
  end

  describe '#739 a cell span prefix after the first cell of a line' do
    it 'reads a mid-line align prefix as the next cell format' do
      core, = expect_round_trip("|===\n| a ^| b\n|===\n")

      cells = core.children.first.rows.flat_map(&:cells)
      expect(cells.map(&:content)).to eq(%w[a b])
      expect(cells.last.alignment).to eq('center')
    end

    it 'keeps a ^ that is not preceded by whitespace in the cell text' do
      core, = expect_round_trip("|===\n| a^| b\n|===\n")

      cells = core.children.first.rows.flat_map(&:cells)
      expect(cells.map(&:content)).to eq(['a^', 'b'])
    end

    it 'reads a mid-line colspan + style prefix (the ISO table form)' do
      core, = expect_round_trip("|===\n.2+^.^h| Description 4+h| Échantillon\n|===\n")

      cells = core.children.first.rows.flat_map(&:cells)
      expect(cells.map(&:content)).to eq(%w[Description Échantillon])
      expect(cells.last.colspan).to eq(4)
      expect(cells.first.rowspan).to eq(2)
      expect(cells.first.vertical_alignment).to eq('middle')
    end
  end

  describe '#740 a bare // line inside a line comment block' do
    it 'parses and round-trips the empty comment line' do
      source = "== Section\n\n// note one\n//\n// note two\n\nText.\n"
      core, text = expect_round_trip(source)

      comments = Array(core.children.first.children).select do |child|
        child.is_a?(Ceradoc::CoreModel::CommentLine)
      end
      expect(comments.map(&:text)).to eq(['note one', '', 'note two'])
      expect(text).to include("// note one\n//\n// note two\n")
    end
  end

  describe '#719 a dangling attribute line at EOF' do
    it 'reads the line as paragraph text inside the section' do
      core, text = expect_round_trip("== T\n\ntext\n\n[cols=\"1,3\"]\n")

      paragraphs = Array(core.children.first.children).select do |child|
        child.is_a?(Ceradoc::CoreModel::ParagraphBlock)
      end
      expect(paragraphs.map(&:content)).to eq(['text', '[cols="1,3"]'])
      expect(text).to include('[cols="1,3"]')
    end

    it 'reads a dangling [source,bash] line at EOF' do
      core, = expect_round_trip("== Starting the server\n\n[source,bash]\n")

      paragraphs = Array(core.children.first.children).select do |child|
        child.is_a?(Ceradoc::CoreModel::ParagraphBlock)
      end
      expect(paragraphs.map(&:content)).to eq(['[source,bash]'])
    end
  end

  describe '#719 literal hash markup in paragraph text' do
    it 'escapes a hash pair so it does not re-read as highlight' do
      core, text = expect_round_trip("prose \\# one \\# two\n")

      expect(core.children.first.content).to eq('prose # one # two')
      expect(text).to include('\# one \#')
    end

    it 'leaves a lone hash untouched' do
      _, text = expect_round_trip("See #376 and #744\n")

      expect(text).to eq('See #376 and #744')
    end

    it 'escapes an unconstrained double hash' do
      core, text = expect_round_trip("literal \\#\\#text\\#\\# here\n")

      expect(core.children.first.content).to eq('literal ##text## here')
      expect(text).to include('\#\#text\#\#')
    end
  end

  describe '#719 list block attributes survive the round trip' do
    it 'keeps list attributes so two definition lists stay separate' do
      source = "[horizontal]\na:: one\nb:: two\n[quote]\nc:: three\n"
      core, text = expect_round_trip(source)

      dlists = core.children.select { |child| child.is_a?(Ceradoc::CoreModel::DefinitionList) }
      expect(dlists.size).to eq(2)
      expect(dlists.map { |list| list.element_attributes.map(&:value) }).to eq([['horizontal'], ['quote']])
      expect(text).to include("[horizontal]\na:: one")
      expect(text).to include("[quote]\nc:: three")
    end
  end
end
