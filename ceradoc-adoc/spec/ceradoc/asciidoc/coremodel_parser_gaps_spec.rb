# frozen_string_literal: true

require 'spec_helper'

# AsciiDoc CoreModel parser gaps from the ISO directives and technical-report
# corpora (ceradoc/ceradoc-ruby#756): nested lists, list-item anchors, named
# footnote reuse, per-cell table specs and row grouping, table block
# attributes, list-after-paragraph inside a delimited block, page breaks and
# trailing link punctuation.
RSpec.describe 'AsciiDoc CoreModel parser gaps (#756)' do
  def parse(text)
    Ceradoc.parse(text, format: :asciidoc)
  end

  def section_titles(node)
    return [] unless node.is_a?(Ceradoc::CoreModel::StructuralElement)

    nested = Array(node.children).flat_map { |child| section_titles(child) }
    return nested unless node.is_a?(Ceradoc::CoreModel::SectionElement)

    [node.title] + nested
  end

  def serialize_ruby_lane(core)
    adoc = Ceradoc::AsciiDoc::Transform::FromCoreModel.transform(core)
    Ceradoc::AsciiDoc::Serializer.serialize(adoc)
  end

  def serialize_engine_lane(core)
    Ceradoc::AsciiDoc.native_serialize_document(core, {})
  end

  # Both serializer lanes agree and the serialized text reparses to the same
  # CoreModel.
  def expect_stable_round_trip(text)
    core = parse(text)
    ruby = serialize_ruby_lane(core)
    engine = serialize_engine_lane(core)
    expect(ruby).to eq(engine)
    reparsed = parse(ruby)
    diff = Ceradoc::Diff.compare(core, reparsed)
    expect(diff).not_to be_changed, "model changed across #{ruby.inspect}"
    [core, ruby]
  end

  describe '1. nested list items' do
    it 'keeps the nested list on its parent item' do
      core, = expect_stable_round_trip(
        "= T\n\n* outer item\n** inner a\n** inner b\n* outer 2\n"
      )
      list = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::ListBlock) }
      expect(list.items.map(&:content)).to eq(['outer item', 'outer 2'])

      nested = list.items.first.nested_list
      expect(nested).to be_a(Ceradoc::CoreModel::ListBlock)
      expect(nested.items.map(&:content)).to eq(['inner a', 'inner b'])
    end
  end

  describe '2. list-item anchors' do
    it 'puts the leading anchor on the ListItem and out of its text' do
      core, text = expect_stable_round_trip(
        "= T\n\n1. [[scls-1-1g]]coordination of the technical work\n2. second\n"
      )
      list = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::ListBlock) }
      first = list.items.first
      expect(first.id).to eq('scls-1-1g')
      expect(first.content).to eq('coordination of the technical work')
      expect(list.items.last.id).to be_nil
      expect(text).to include('1. [[scls-1-1g]]coordination of the technical work')
    end

    it 'reads anchors on nested list items too' do
      core = parse("= T\n\n* outer\n** [[inner-id]]inner\n")
      outer = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::ListBlock) }
      inner = outer.items.first.nested_list.items.first
      expect(inner.id).to eq('inner-id')
      expect(inner.content).to eq('inner')
    end
  end

  describe '3. named footnote reuse' do
    it 'repeats the named footnote content for footnote:name[]' do
      core, = expect_stable_round_trip(
        "= T\n\nA footnote:f1[first note] B footnote:f1[] C\n"
      )
      para = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::ParagraphBlock) }
      footnotes = para.children.select do |c|
        c.is_a?(Ceradoc::CoreModel::FootnoteElement)
      end
      expect(footnotes.length).to eq(2)
      expect(footnotes.map(&:target)).to eq(%w[f1 f1])
      expect(footnotes.map(&:content)).to eq(['first note', 'first note'])
      expect(para.content).to eq('A first note B first note C')
    end

    it 'resolves reuse across table cells' do
      core = parse(<<~ADOC)
        = T

        |===
        | first footnote:fn[the note] | second footnote:fn[] |
        |===
      ADOC
      table = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::Table) }
      footnotes = table.rows.flat_map(&:cells).flat_map(&:children).select do |c|
        c.is_a?(Ceradoc::CoreModel::FootnoteElement)
      end
      expect(footnotes.map(&:content)).to eq(['the note', 'the note'])
    end
  end

  describe '4. table cell specs' do
    it 'reads h| as a header cell outside the first row' do
      core, = expect_stable_round_trip(
        "= T\n\n[cols=\"3*\"]\n|===\nh| A | B | C\nh| D | E | F\n|===\n"
      )
      table = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::Table) }
      expect(table.rows[0].cells.map(&:header)).to eq([true, false, false])
      expect(table.rows[1].cells.map(&:header)).to eq([true, false, false])
      expect(table.rows[1].cells.map(&:content)).to eq(%w[D E F])
    end

    it 'decodes spans and alignments per cell' do
      core, = expect_stable_round_trip(
        "= T\n\n|===\n" \
        "2+^.^h| A | B\n" \
        ".2+^.^h| C | D\n" \
        "^.^h| E\n" \
        "|===\n"
      )
      table = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::Table) }
      a, b = table.rows[0].cells
      expect(a.content).to eq('A')
      expect(a.colspan).to eq(2)
      expect(a.alignment).to eq('center')
      expect(a.vertical_alignment).to eq('middle')
      expect(a.header).to be true
      expect(b.content).to eq('B')

      c, d, e = table.rows[1].cells
      expect(c.content).to eq('C')
      expect(c.rowspan).to eq(2)
      expect(c.header).to be true
      expect(d.content).to eq('D')
      expect(e.content).to eq('E')
      expect(e.header).to be true
    end

    it 'groups rows by column slots accounting for rowspans' do
      core = parse(<<~ADOC)
        = T

        |===
        .2+^.^h| Project stage 2+^.^h| Associated document
        ^.^h| Name ^.^h| Abbreviation

        h| Preliminary stage | Preliminary work item footnote:f1[note] | PWI
        h| Proposal stage | New work item proposal footnote:f1[] | NP
        |===
      ADOC
      table = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::Table) }
      expect(table.rows.map { |row| row.cells.length }).to eq([2, 2, 3, 3])
      expect(table.rows[1].cells.map(&:content)).to eq(%w[Name Abbreviation])
      expect(table.rows[2].cells.map(&:content))
        .to eq(['Preliminary stage', 'Preliminary work item note', 'PWI'])
      expect(table.rows[3].cells.map(&:content))
        .to eq(['Proposal stage', 'New work item proposal note', 'NP'])
    end
  end

  describe '5. table block attribute list' do
    it 'records [%unnumbered] on the Table' do
      core, text = expect_stable_round_trip(
        "= T\n\n[%unnumbered]\n|===\n| A | B\n|===\n"
      )
      table = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::Table) }
      entries = Array(table.element_attributes).map { |attr| [attr.name, attr.value] }
      expect(entries).to include(['positional', '%unnumbered'])
      expect(text).to include("[%unnumbered]\n|===\n")
    end
  end

  describe '6. list directly after a paragraph line in a delimited block' do
    it 'keeps the bullet lines in the paragraph text' do
      core = parse(<<~ADOC)
        = T

        [NOTE]
        ====
        This Technical Report distinguishes four translation types:
        * one way ODF to OOXML translation;
        * round trip.
        ====
      ADOC
      note = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::AnnotationBlock) }
      expect(note.children.length).to eq(1)
      para = note.children.first
      expect(para).to be_a(Ceradoc::CoreModel::ParagraphBlock)
      expect(para.content).to eq(
        'This Technical Report distinguishes four translation types: ' \
        '* one way ODF to OOXML translation; * round trip.'
      )
    end

    it 'still starts a list after a blank line inside the block' do
      core = parse(<<~ADOC)
        = T

        [NOTE]
        ====
        paragraph

        * one
        * two
        ====
      ADOC
      note = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::AnnotationBlock) }
      expect(note.children.map(&:class))
        .to eq([Ceradoc::CoreModel::ParagraphBlock, Ceradoc::CoreModel::ListBlock])
    end

    it 'stops a paragraph run at a nested block boundary inside the block' do
      core = parse(<<~ADOC)
        = T

        [NOTE]
        ====
        paragraph
        [example]
        ====
        nested example
        ====
        ====
      ADOC
      note = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::AnnotationBlock) }
      expect(note.children.map(&:class))
        .to eq([Ceradoc::CoreModel::ParagraphBlock, Ceradoc::CoreModel::ExampleBlock])
      expect(note.children.first.content).to eq('paragraph')
      expect(note.children.last.content).to eq('nested example')
    end
  end

  describe '7. page break' do
    it 'emits a page-break block between the surrounding paragraphs' do
      core, text = expect_stable_round_trip("= T\n\nbefore\n<<<\nafter\n")
      paras = core.children.grep(Ceradoc::CoreModel::ParagraphBlock)
      expect(paras.map(&:content)).to eq(%w[before after])
      page_break = core.children.find do |child|
        child.is_a?(Ceradoc::CoreModel::Block) &&
          child.block_semantic_type == 'page_break'
      end
      expect(page_break).not_to be_nil
      expect(core.children.map(&:content).join).not_to include('<<<')
      expect(text).to include("<<<\n")
    end
  end

  describe '8. link target trailing sentence punctuation' do
    it 'leaves the trailing period outside the link target' do
      core, = expect_stable_round_trip(
        "= T\n\nSee https://www.iec.ch/dyn/www/f?p=103:47:0::::FSP_ORG_ID,FSP_LANG_ID:3228,25.\n"
      )
      para = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::ParagraphBlock) }
      link = para.children.find { |c| c.is_a?(Ceradoc::CoreModel::LinkElement) }
      expect(link.target)
        .to eq('https://www.iec.ch/dyn/www/f?p=103:47:0::::FSP_ORG_ID,FSP_LANG_ID:3228,25')
      expect(para.children.last).to be_a(Ceradoc::CoreModel::TextContent)
      expect(para.children.last.text).to eq('.')
      expect(para.content)
        .to eq('See https://www.iec.ch/dyn/www/f?p=103:47:0::::FSP_ORG_ID,FSP_LANG_ID:3228,25.')
    end

    it 'keeps internal punctuation and explicit link text' do
      core = parse("= T\n\nSee https://example.com/a.b?x=1, https://example.com/x[y].\n")
      para = core.children.find { |c| c.is_a?(Ceradoc::CoreModel::ParagraphBlock) }
      links = para.children.grep(Ceradoc::CoreModel::LinkElement)
      expect(links.map(&:target))
        .to eq(['https://example.com/a.b?x=1', 'https://example.com/x'])
      expect(links.last.content).to eq('y')
    end
  end

  describe '9. block headers and list continuations preserve section scope' do
    cases = {
      'a table attribute before the table' => <<~ADOC,
        === Top

        text

        [[t]]
        .Title
        [table]
        [cols="1"]
        |===
        | A
        |===

        ==== Next

        text
      ADOC
      'duplicate example%collapsible attributes' => <<~ADOC,
        === Top

        text

        [[ex]]
        .Title
        [example%collapsible]
        ====
        body
        ====

        [example%collapsible]
        .Title2
        [example%collapsible]
        ====
        body2
        ====

        ==== Next

        text
      ADOC
      'a list continuation NOTE after a blank line' => <<~ADOC,
        === Top

        text

        * item

        +
        NOTE: note

        * item2

        ==== Next

        text
      ADOC
      'a list continuation open block with stem' => <<~ADOC,
        === Top

        text

        . item
        +
        --
        [stem%unnumbered]
        ++++
        x = y
        ++++
        --

        para

        ==== Next

        text
      ADOC
      'a table attribute before the anchor and title' => <<~ADOC,
        === Top

        text

        [table]
        [[t]]
        .Title
        [cols="1"]
        |===
        | A
        |===

        ==== Next

        text
      ADOC
      'a table attribute between the anchor and title' => <<~ADOC,
        === Top

        text

        [[t]]
        [table]
        .Title
        [cols="1"]
        |===
        | A
        |===

        ==== Next

        text
      ADOC
      'a block delimiter with trailing whitespace' => <<~ADOC,
        === Top

        text

        [example%collapsible]
        ====\x20
        body
        ====

        ==== Next

        text
      ADOC
      'a standalone plus paragraph before an open block' => <<~ADOC
        === Top

        text

        . item
        +
        --
        open body
        --

        para

        +
        --
        stem body
        --

        ==== Next

        text
      ADOC
    }

    cases.each do |name, source|
      it "keeps the following section nested after #{name}" do
        core = parse(source)

        expect(core.children.length).to eq(1)
        top = core.children.first
        expect(top).to be_a(Ceradoc::CoreModel::SectionElement)
        expect(top.title).to eq('Top')
        expect(section_titles(top)).to eq(%w[Top Next])
      end
    end
  end

  describe '10. whitespace-only lines inside delimited blocks' do
    cases = {
      'a space-only line in an example block' => <<~ADOC,
        === Top

        text

        ====
        foo
        \x20
        bar
        ====

        ==== Next

        text
      ADOC
      'a tab-only line in an example block' => <<~ADOC,
        === Top

        text

        ====
        foo
        \t
        bar
        ====

        ==== Next

        text
      ADOC
      'a whitespace-only line in an open block' => <<~ADOC,
        === Top

        text

        --
        foo
        \x20
        bar
        --

        ==== Next

        text
      ADOC
      'a whitespace-only line between nested example blocks in an open block' => <<~ADOC,
        === Top

        text

        --
        ====
        one
        ====
        \x20
        ====
        two
        ====
        --

        ==== Next

        text
      ADOC
      'a whitespace-only line before a definition list in an example block' => <<~ADOC
        === Top

        text

        ====
        In this designation:
        \x20
        T:: symbol for the shape
        ====

        ==== Next

        text
      ADOC
    }

    cases.each do |name, source|
      it "keeps the following section nested after #{name}" do
        core = parse(source)

        expect(core.children.length).to eq(1)
        top = core.children.first
        expect(top).to be_a(Ceradoc::CoreModel::SectionElement)
        expect(top.title).to eq('Top')
        expect(section_titles(top)).to eq(%w[Top Next])
      end
    end

    it 'treats a whitespace-only line as a paragraph break inside an example block' do
      core = parse(<<~ADOC)
        === Top

        ====
        foo
        \x20
        bar
        ====

        ==== Next

        text
      ADOC
      top = core.children.first
      block = top.children.find { |c| c.is_a?(Ceradoc::CoreModel::ExampleBlock) }

      expect(block.children.map(&:content)).to eq(%w[foo bar])
    end
  end

  describe '11. consecutive block anchors before a section heading' do
    it 'keeps the section and uses the last authored anchor as its id' do
      core = parse(<<~ADOC)
        = T
        :docfile: t.adoc

        [[SE_Part_Art_Sect_Div]]
        [[SE_Part]]
        [[SE_Art]]
        [[SE_Sect]]
        [[SE_Div]]
        ==== Part Art

        Text.

        == Next

        Next text.
      ADOC

      expect(core.children.map(&:class)).to eq(
        [
          Ceradoc::CoreModel::HeaderElement,
          Ceradoc::CoreModel::SectionElement,
          Ceradoc::CoreModel::SectionElement
        ]
      )
      part, next_section = core.children.last(2)
      expect(part.title).to eq('Part Art')
      expect(part.id).to eq('SE_Div')
      expect(part.explicit_id).to be true
      expect(part.children.map(&:content)).to eq(['Text.'])
      expect(next_section.title).to eq('Next')
      expect(next_section.id).to eq('_next')
      expect(next_section.explicit_id).to be_nil
    end

    it 'marks a single authored anchor and leaves generated ids unflagged' do
      core = parse(<<~ADOC)
        = T

        [[s1]]
        === Examples

        text

        === After

        text
      ADOC
      examples, after = core.children.last(2)
      expect(examples.id).to eq('s1')
      expect(examples.explicit_id).to be true
      expect(after.id).to eq('_after')
      expect(after.explicit_id).to be_nil
    end
  end
end
