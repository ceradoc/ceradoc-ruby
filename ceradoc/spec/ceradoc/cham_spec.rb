# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'tmpdir'

RSpec.describe Ceradoc::Cham do
  let(:source) do
    <<~CHAM
      ---
      id: 85
      title: 小池
      date:
        dynasty: 宋
      genre: poetry
      ---

      {1}泉眼{/1}無聲{2}惜{/2}細流，


      ## 注釋

      {1} meaning [泉眼][泉水的出口。]

      {1} pron type:pinyin lang:cmn [quán yǎn]

      @verse:0:1-2 commentary [
      註釋內容。
      ]
    CHAM
  end

  it 'parses one typed model for both CHAM representations' do
    model = described_class.parse(source)
    expect(model.frontmatter.title).to eq('小池')
    expect(model.text_blocks.first.text).to eq('泉眼無聲惜細流，')
    expect(model.markers.map { |m| [m.id, m.offset, m.length, m.text] })
      .to eq([[1, 0, 2, '泉眼'], [2, 4, 1, '惜']])
    expect(model.sections.first.name).to eq('注釋')
    expect(model.sections.first.entries.first.value).to eq('泉水的出口。')
    expect(model.sections.first.entries.last.value).to include('註釋內容。')
  end

  it 'serializes both native representations from the same model' do
    model = described_class.parse(source)
    markdown = described_class.serialize(model)
    adoc = described_class.serialize(model, representation: 'adoc')

    expect(markdown).to include('## 注釋')
    expect(adoc).to include('== 注釋')
    expect(described_class.parse(markdown).text_blocks.first.text).to eq('泉眼無聲惜細流，')
    expect(described_class.parse(adoc, representation: 'adoc').sections.first.name).to eq('注釋')
  end

  it 'bridges annotations into CoreModel as typed spans' do
    core = Ceradoc.parse(source, format: :cham)
    expect(core).to be_a(Ceradoc::CoreModel::DocumentElement)
    expect(core.annotations.map(&:kind)).to eq(%w[meaning pron commentary])
    expect(core.annotations.first).to be_a(Ceradoc::CoreModel::AnnotationSpan)
    rebuilt = described_class.serialize(core)
    expect(rebuilt).to include('注釋')
  end

  it 'normalizes declarative CJK marker aliases into the shared CHAM model' do
    cjk = "---\nid: 1\ntitle: 試\ngenre: prose\n---\n\n【1】文字【/1】\n"
    model = described_class.parse(cjk, markup_profile: :cjk)
    expect(model.text_blocks.first.text).to eq('文字')
    expect(model.markers.first.text).to eq('文字')
  end

  it 'validates marker references through the format-level validator' do
    broken = source.sub('{1}泉眼{/1}', '{9}泉眼{/9}')
    diagnostics = described_class.validate(described_class.parse(broken))
    expect(diagnostics.map(&:code)).to include('CHAM005')
  end

  it 'preserves text-quoted targets and era metadata through the CoreModel bridge' do
    text = <<~CHAM
      ---
      id: 9
      title: 題
      genre: prose
      ---

      正文。

      ## 注釋
      @eraCode: SR
      @[正文] commentary [釋文]
    CHAM
    core = Ceradoc.parse(text, format: :cham)
    expect(core.annotations.first.target).to eq('@[正文]')
    expect(core.annotations.first.era_code).to eq('SR')
    rebuilt = described_class.serialize(core)
    expect(rebuilt).to include('@[正文] commentary [釋文]')
    expect(rebuilt).to include('@eraCode: SR')
  end

  it 'does not confuse a target-first annotation entry with section metadata' do
    text = <<~CHAM
      ---
      id: 1
      title: 題
      genre: prose
      ---

      正文。

      ## 注釋
      @title commentary [題解]

      @verse:1:0-1 commentary [首句註]
    CHAM
    model = described_class.parse(text)
    entries = model.sections.first.entries
    expect(entries.map(&:kind)).to eq(%w[commentary commentary])
    expect(entries.map { |entry| entry.target.type }).to eq(%w[title verse])
    expect(entries.first.value).to eq('題解')
  end

  it 'round-trips annotation section era_code metadata' do
    text = <<~CHAM
      ---
      id: 1
      title: 題
      genre: prose
      ---

      正文。

      ## 注釋
      @eraCode: SR
      @nature: zhu
      @title commentary [題解]
    CHAM
    model = described_class.parse(text)
    section = model.sections.first
    expect(section.meta.era_code).to eq('SR')
    expect(section.meta.nature).to eq('zhu')
    roundtripped = described_class.parse(described_class.serialize(model))
    expect(roundtripped.sections.first.meta.era_code).to eq('SR')
    expect(roundtripped.sections.first.entries.first.target.type).to eq('title')
  end

  it 'round-trips primary, secondary and part frontmatter through mappings' do
    primary = <<~CHAM
      ---
      id: 7
      title: 詩
      title-en: Poem
      contributors:
        - ref: p1
          role: author
          title: 作者
      date:
        dynasty: 唐
        era: 開元
        eraCode: KYZ
        era_year: 10
        iso: 722
      genre: poetry
      source:
        text: 全唐詩
        textRef: qts
        pieceRef: 3
        relation: standalone
        range:
          start: 1
          end: 2
      hierarchy:
        - level: 卷
          index: 1
          label: 一
      ---

      正文。
    CHAM
    model = described_class.parse(primary)
    expect(model.frontmatter.contributors.first.ref).to eq('p1')
    expect(model.frontmatter.date.era_code).to eq('KYZ')
    expect(model.frontmatter.source.range.end).to eq('2')
    expect(model.frontmatter.hierarchy.first.level).to eq('卷')
    serialized = described_class.serialize(model)
    expect(described_class.parse(serialized).frontmatter.title_en).to eq('Poem')

    secondary = "---\nbase: 7\ncontributor: p2\nrole: annotator\nnature: zhu\n---\n\n正文。\n"
    expect(described_class.parse(described_class.parse(secondary).then { |m| described_class.serialize(m) })
      .frontmatter.type).to eq('secondary')

    part = "---\npart: 2\ngroup: 卷\ntitle: 卷二\n---\n\n正文。\n"
    expect(described_class.parse(part).frontmatter.type).to eq('part')
  end

  it 'parses cham.md and cham.adoc files into the same typed model shape' do
    Dir.mktmpdir do |dir|
      md_path = File.join(dir, 'piece.cham.md')
      adoc_path = File.join(dir, 'piece.cham.adoc')
      File.write(md_path, source)
      File.write(adoc_path, source.sub('## 注釋', '== 注釋'))

      expect(Ceradoc.detect_format(md_path)).to eq(:cham)
      expect(Ceradoc.detect_format(adoc_path)).to eq(:cham)

      md_model = described_class.parse_file(md_path)
      adoc_model = described_class.parse_file(adoc_path)
      expect(md_model.representation).to eq('markdown')
      expect(adoc_model.representation).to eq('adoc')
      expect(adoc_model.markers.map { |m| [m.id, m.offset, m.length, m.text] })
        .to eq(md_model.markers.map { |m| [m.id, m.offset, m.length, m.text] })
      expect(adoc_model.sections.first.entries.map(&:value))
        .to eq(md_model.sections.first.entries.map(&:value))

      expect(Ceradoc.parse_file(md_path)).to be_a(Ceradoc::CoreModel::DocumentElement)
      expect(Ceradoc.parse_file(adoc_path)).to be_a(Ceradoc::CoreModel::DocumentElement)
    end
  end

  it 'serializes either CHAM representation through Ceradoc.serialize' do
    model = described_class.parse(source)
    markdown = Ceradoc.serialize(model, to: :cham)
    adoc = Ceradoc.serialize(model, to: :cham, representation: 'adoc')

    expect(markdown).to include('## 注釋')
    expect(adoc).to include('== 注釋')
  end

  it 'preserves markers, frontmatter, configuration and annotation metadata through CoreModel' do
    text = <<~CHAM
      ---
      id: 7
      title: 詩
      title-en: Poem
      contributors:
        - ref: p1
          role: author
          title: 作者
      date:
        dynasty: 唐
        era: 開元
        eraCode: KYZ
      genre: poetry
      source:
        text: 全唐詩
        textRef: qts
        pieceRef: 3
        range:
          start: 1
          end: 2
      hierarchy:
        - level: 卷
          index: 1
          label: 一
      book:
        id: bk
        title: 唐詩
        layers:
          - name: base
            order: 0
      layers:
        - name: local
          order: 1
      ---

      {1}泉眼{/1}無聲{2}惜{/2}細流，

      ## 注釋
      @eraCode: SR
      @nature: zhu
      @[正文] commentary [釋文]
    CHAM
    core = Ceradoc.parse(text, format: :cham)
    rebuilt = described_class.parse(Ceradoc.serialize(core, to: :cham))

    expect(rebuilt.text_blocks.first.text).to eq('泉眼無聲惜細流，')
    expect(rebuilt.markers.map { |m| [m.id, m.offset, m.length, m.text] })
      .to eq([[1, 0, 2, '泉眼'], [2, 4, 1, '惜']])
    expect(rebuilt.frontmatter.title_en).to eq('Poem')
    expect(rebuilt.frontmatter.contributors.first.ref).to eq('p1')
    expect(rebuilt.frontmatter.date.era_code).to eq('KYZ')
    expect(rebuilt.frontmatter.source.text_ref).to eq('qts')
    expect(rebuilt.frontmatter.source.range.end).to eq('2')
    expect(rebuilt.frontmatter.hierarchy.first.level).to eq('卷')
    expect(rebuilt.book.title).to eq('唐詩')
    expect(rebuilt.book.layers.map(&:name)).to eq(['base'])
    expect(rebuilt.layers.map(&:name)).to eq(['local'])
    section = rebuilt.sections.first
    expect(section.meta.era_code).to eq('SR')
    expect(section.meta.nature).to eq('zhu')
    expect(section.entries.first.target).to be_a(Ceradoc::Cham::Model::AnnotationTarget)
    expect(section.entries.first.target.quote).to eq('正文')
  end

  it 'reports malformed markers, brackets and targets with source locations' do
    text = <<~CHAM
      ---
      id: 1
      title: 題
      genre: prose
      ---

      {1}abc

      ## 注釋
      @bogus commentary [題解]

      {1} meaning [opened
    CHAM
    model = described_class.parse(text)
    diagnostics = described_class.validate(model)
    codes = diagnostics.map(&:code)

    expect(codes).to include('CHAM007', 'CHAM008', 'CHAM009')
    expect(diagnostics.select { |d| %w[CHAM007 CHAM008 CHAM009].include?(d.code) }.map(&:line))
      .to all(be_a(Integer))
    expect(diagnostics.select { |d| %w[CHAM007 CHAM008 CHAM009].include?(d.code) }.map(&:column))
      .to all(be_a(Integer))
  end

  it 'tokenizes through the sealed CHAM PARG artifact' do
    expect(File).to exist(described_class::Parser::ARTIFACT_PATH)
    artifact = Parsanol::PARG::Artifact.load(described_class::Parser::ARTIFACT_PATH)
    raw = artifact.parse('document', source)
    tokens = raw.is_a?(Hash) ? raw.values.first : raw
    expect(tokens.map { |entry| entry.values.first.to_s }.join).to eq(source)
  end

  it 'keeps the sealed CHAM PARG artifact in sync with the grammar source' do
    skip 'native extension unavailable' unless Ceradoc::Native.available?

    compiled = JSON.parse(
      Ceradoc::Native.compile_artifact(File.read(described_class::Parser::SOURCE_PATH), nil)
    )
    committed = JSON.parse(File.read(described_class::Parser::ARTIFACT_PATH))
    expect(compiled['semantics_hash']).to eq(committed['semantics_hash'])
    expect(compiled['source_hash']).to eq(committed['source_hash'])
  end

  it 'resolves book inheritance, layers, parts and registry references explicitly' do
    base_text = <<~CHAM
      ---
      id: base-piece
      title: 底本
      genre: poetry
      book:
        id: bk
        title: 唐詩
        layers:
          - name: base
            order: 0
          - name: notes
            order: 1
            parent: base
        parts:
          - id: p2
            part: 2
            order: 2
          - id: p1
            part: 1
            order: 1
        registries:
          - id: reg1
            name: works
            entries:
              - key: qts
                value: 全唐詩
      ---

      正文。
    CHAM
    secondary_text = <<~CHAM
      ---
      base: base-piece
      id: s1
      title: 注
      layers:
        - name: local
          order: 2
      ---

      注文。

      ## 注釋
      @title commentary registry:works.qts [題解]
    CHAM
    part1 = "---\nid: p1\npart: 1\ntitle: 卷一\n---\n\n一。\n"
    part2 = "---\nid: p2\npart: 2\ntitle: 卷二\n---\n\n二。\n"
    base = described_class.parse(base_text)
    secondary = described_class.parse(secondary_text)
    parts = [described_class.parse(part2), described_class.parse(part1)]

    resolved = described_class.resolve(secondary, pieces: [base], parts: parts)

    expect(resolved.frontmatter.type).to eq('secondary')
    expect(resolved.frontmatter.genre).to eq('poetry')
    expect(resolved.book.title).to eq('唐詩')
    expect(resolved.layers.map(&:name)).to eq(%w[base notes local])
    expect(resolved.parts.map { |part| part.frontmatter.id }).to eq(%w[p1 p2])
    param = resolved.sections.first.entries.first.params.first
    expect(param.resolved_value).to eq('全唐詩')
    expect(secondary.layers.map(&:name)).to eq(['local'])
    expect(secondary.sections.first.entries.first.params.first.resolved_value).to be_nil
  end

  describe 'conformance fixes (ceradoc-ruby #867, #868 and parser parity)' do
    def wrap(body)
      "---\nid: 1\ntitle: T\ngenre: prose\n---\n\n#{body}"
    end

    it 'measures marker offsets and lengths in UTF-16 code units' do
      doc = described_class.parse(wrap("{1}𡾟abc{/1}\n"))
      marker = doc.markers.first
      expect([marker.offset, marker.length, marker.text]).to eq([0, 5, '𡾟abc'])

      doc = described_class.parse(wrap("𡾟{1}abc{/1}\n"))
      marker = doc.markers.first
      expect([marker.offset, marker.length, marker.text]).to eq([2, 3, 'abc'])
    end

    it 'trims Unicode whitespace (U+3000, U+FEFF) from text blocks' do
      doc = described_class.parse(wrap("\u3000\u3000{1}abc{/1}\n"))
      expect(doc.text_blocks.first.text).to eq('abc')
      expect([doc.markers.first.offset, doc.markers.first.length]).to eq([0, 3])

      doc = described_class.parse(wrap("\uFEFF{1}abc{/1}\n"))
      expect(doc.text_blocks.first.text).to eq('abc')
      expect(doc.markers.first.offset).to eq(0)
    end

    it 'does not infer the adoc representation from a `== ` text line' do
      src = "#{wrap("Some text.\n\n== 這是文字不是標題\n\n")}## 注釋\n\n{1} meaning [x]\n"
      doc = described_class.parse(src)
      expect(doc.representation).to eq('markdown')
      expect(doc.text_blocks.map(&:text)).to eq(['Some text.', '== 這是文字不是標題'])
      expect(doc.sections.map(&:name)).to eq(['注釋'])
      expect(doc.sections.first.entries.length).to eq(1)
    end

    it 'reports 1-based file line numbers for blocks and markers' do
      doc = described_class.parse("---\nid: 1\ntitle: T\ngenre: prose\n---\n\nabc\n")
      block = doc.text_blocks.first
      expect([block.line_start, block.line_end]).to eq([7, 7])

      doc = described_class.parse("---\nid: 1\ntitle: T\ngenre: prose\n---\n\n{1}abc\n")
      diagnostic = doc.diagnostics.first
      expect([diagnostic.code, diagnostic.line, diagnostic.column]).to eq(['CHAM007', 7, 1])
    end

    it 'round-trips an empty annotation section through CoreModel' do
      src = "#{wrap("text\n\n")}## 注釋\n"
      out = described_class.serialize(described_class.parse_to_core(src))
      expect(out).to include('## 注釋')
      expect(described_class.parse(out).sections.length).to eq(1)
    end

    it 'preserves frontmatter scalars, empty hierarchy and absent relation defaults' do
      src = <<~CHAM
        ---
        id: 7
        title: T
        source:
          edition: 四庫全書本
        hierarchy:
          - level: 篇
            index: 1
            parent: 3
        customField: keep-me
        genre: prose
        ---

        text
      CHAM
      out = described_class.serialize(described_class.parse_to_core(src))
      reparsed = described_class.parse(out)
      expect(reparsed.frontmatter.id).to eq(7)
      expect(reparsed.frontmatter.hierarchy.first.parent).to eq(3)
      expect(reparsed.frontmatter.source.relation).to be_nil
      expect(out).not_to include("id: '7'")

      src = "---\nid: 7\ntitle: T\nhierarchy: []\ngenre: prose\n---\n\ntext\n"
      out = described_class.serialize(described_class.parse_to_core(src))
      expect(out).to include('hierarchy: []')
    end

    it 'accepts properly interleaved markers and warns only on ID gaps' do
      src = "#{wrap("{1}力拔{2}山兮{/1}氣蓋{/2}世。\n\n")}## 注釋\n\n{1} meaning [a]\n\n{2} meaning [b]\n"
      diagnostics = Ceradoc::Cham::Validator.validate(described_class.parse(src))
      expect(diagnostics.map(&:code)).not_to include('CHAM011')

      src = "#{wrap("{1}abc{/1} {3}def{/3}\n\n")}## 注釋\n\n{1} meaning [a]\n\n{3} meaning [b]\n"
      diagnostics = Ceradoc::Cham::Validator.validate(described_class.parse(src))
      gap = diagnostics.find { |d| d.code == 'CHAM012' }
      expect(gap).not_to be_nil
      expect(gap.severity).to eq('warning')
      expect(gap.message).to include('1')
      expect(gap.message).to include('3')
    end

    it 'validates missing frontmatter and document-type required fields' do
      diagnostics = Ceradoc::Cham::Validator.validate(described_class.parse("abc\n"))
      expect(diagnostics.map(&:message)).to include('missing CHAM frontmatter')

      src = "---\nbase: text.cham.md\ntype: secondary\n---\n\n## 注釋\n"
      diagnostics = Ceradoc::Cham::Validator.validate(described_class.parse(src))
      codes = diagnostics.map { |d| [d.code, d.message] }
      expect(codes).to include(['CHAM002', 'secondary CHAM frontmatter missing contributor'])
      expect(codes).to include(['CHAM002', 'secondary CHAM frontmatter missing role'])

      src = "---\npart: 0\ntitle: T\n---\n\n## 注釋\n"
      diagnostics = Ceradoc::Cham::Validator.validate(described_class.parse(src))
      expect(diagnostics.map(&:message)).to include('part CHAM frontmatter missing required field: part (positive integer)')
    end

    it 'parses and round-trips @range selection targets' do
      body = "第一段{1}甲乙{/1}丙丁戊。\n\n第二段己庚辛壬癸。\n\n第三段子丑寅卯辰。\n\n"
      src = "#{wrap(body)}## 注釋\n\n@range:char:0:3-char:2:4 meaning [甲乙][說明]\n"
      doc = described_class.parse(src)
      target = doc.sections.first.entries.first.target
      expect(target.type).to eq('range')
      expect(target.start_operand.ref.kind).to eq('char')
      expect(target.start_operand.ref.block).to eq(0)
      expect(target.start_operand.ref.offset).to eq(3)
      expect(target.end_operand.ref.block).to eq(2)
      expect(target.end_operand.ref.offset).to eq(4)

      out = described_class.serialize(doc)
      expect(out).to include('@range:char:0:3-char:2:4 meaning [甲乙][說明]')
      core_out = described_class.serialize(described_class.parse_to_core(src))
      expect(core_out).to include('@range:char:0:3-char:2:4')

      lines = [
        '@range:marker:1.end-block:2.start meaning [邊界][說明]',
        '@range:quote:1:[第二段] meaning [引文][說明]',
        '@range:x-page:3:end-block:1 meaning [擴充][說明]',
        '@range:note:0:0 meaning [註][說明]',
        '@range:title meaning [題][說明]',
        '@range:piece meaning [全篇][說明]'
      ]
      src = "#{wrap(body)}## 注釋\n\n#{lines.join("\n\n")}\n"
      out = described_class.serialize(described_class.parse(src))
      lines.each { |line| expect(out).to include(line) }
    end

    it 'maps legacy @verse:L to a whole-block target' do
      src = "#{wrap("第一段。\n\n第二段。\n\n")}## 注釋\n\n@verse:1 meaning [整段][說明]\n"
      doc = described_class.parse(src)
      target = doc.sections.first.entries.first.target
      expect(target.type).to eq('verse-all')
      expect(target.line).to eq(1)
      expect(described_class.serialize(doc)).to include('@v:1 meaning [整段][說明]')
    end

    it 'validates range selections with CHAM013-CHAM016' do
      body = "第一段甲乙丙丁戊。\n\n第二段己庚辛壬癸。\n\n"
      valid = "#{wrap(body)}## 注釋\n\n@range:block:0-block:1 meaning [全篇][說明]\n"
      codes = Ceradoc::Cham::Validator.validate(described_class.parse(valid)).map(&:code)
      expect(codes & %w[CHAM013 CHAM014 CHAM015 CHAM016]).to eq([])

      entries = [
        '@range:block:1-block:0 meaning [a][b]',
        '@range:char:0:2-char:0:2 meaning [a][b]',
        '@range:block:9 meaning [a][b]',
        '@range:block:0-title meaning [a][b]',
        '@range:x-foo:1 meaning [a][b]',
        '@range:note:0:9 meaning [a][b]',
        '@range:quote:[不存在] meaning [a][b]'
      ]
      src = "#{wrap(body)}## 注釋\n\n#{entries.join("\n\n")}\n"
      diagnostics = Ceradoc::Cham::Validator.validate(described_class.parse(src))
      pairs = diagnostics.map { |d| [d.code, d.message] }
      expect(pairs).to include(['CHAM015', 'Range start is after range end'])
      expect(pairs).to include(['CHAM015', 'Range selection is empty'])
      expect(pairs.any? { |code, msg| code == 'CHAM014' && msg.include?('non-existent text block 9') }).to be(true)
      expect(pairs.any? { |code, msg| code == 'CHAM016' && msg.include?('both be in the text space') }).to be(true)
      expect(pairs.any? { |code, msg| code == 'CHAM013' && msg.include?('Unsupported extension reference') }).to be(true)
      expect(pairs.any? { |code, msg| code == 'CHAM014' && msg.include?('does not exist') }).to be(true)
      expect(pairs.any? { |code, msg| code == 'CHAM014' && msg.include?('not found') }).to be(true)
    end
  end

  it 'carries annotations into DOCX and OSCAL outputs' do
    core = Ceradoc.parse(source, format: :cham)

    xml = Ceradoc.serialize(core, to: :docx).to_xml
    expect(xml).to include('注釋')
    expect(xml).to include('meaning')
    expect(xml).to include('泉眼')
    expect(xml).to include('泉水的出口。')
    expect(xml).to include('commentary')

    catalog = YAML.safe_load(Ceradoc.serialize(core, to: :oscal)).fetch('catalog')
    remarks = catalog.fetch('metadata').fetch('remarks')
    expect(remarks).to include('[注釋] meaning ({1}) 泉眼: 泉水的出口。')
    expect(remarks).to include('[注釋] pron ({1}) [type: pinyin, lang: cmn]: quán yǎn')
    expect(remarks).to include('[注釋] commentary (@verse:0:1-2): 註釋內容。')
  end

  it 'carries annotations into Mirror nodes and round-trips through Mirror' do
    core = Ceradoc.parse(source, format: :cham)
    mirror = Ceradoc::Mirror.transform(core).to_hash
    section = mirror.fetch('content').find { |node| node['type'] == 'annotation_section' }
    expect(section).not_to be_nil
    expect(section.dig('attrs', 'name')).to eq('注釋')
    first = section.fetch('content').first
    expect(first).to include(
      'type' => 'annotation',
      'attrs' => include(
        'target' => '{1}', 'kind' => 'meaning', 'marker_id' => 1,
        'headword' => '泉眼', 'value' => '泉水的出口。'
      )
    )
    second = section.fetch('content')[1]
    expect(second.dig('attrs', 'params')).to include(
      { 'key' => 'type', 'value' => 'pinyin' },
      { 'key' => 'lang', 'value' => 'cmn' }
    )

    rebuilt = Ceradoc::Mirror::MirrorToCoreModel.new.call(Ceradoc::Mirror.from_hash(mirror))
    expect(rebuilt.annotation_sections.first.name).to eq('注釋')
    expect(rebuilt.annotations.map(&:target)).to eq(['{1}', '{1}', '@verse:0:1-2'])
    expect(Ceradoc::Mirror.transform(rebuilt).to_hash).to eq(mirror)
  end
  it 'passes the shared CHAM conformance corpus' do
    dir = ENV['CHAM_CONFORMANCE_DIR'] || File.expand_path('../../../../cham-format/conformance/cham', __dir__)
    skip "CHAM conformance corpus not found at #{dir}" unless Dir.exist?(dir)

    manifest = YAML.safe_load_file(File.join(dir, 'manifest.yaml'))
    manifest.fetch('cases').each do |c|
      source = File.read(File.join(dir, c.fetch('path')))
      model = described_class.parse(source)
      diagnostics = Ceradoc::Cham::Validator.validate(model)
      has_error = diagnostics.any? { |d| d.severity == 'error' }
      expect(!has_error).to eq(c.fetch('valid')), "#{c['name']}: #{diagnostics.map { |d| [d.code, d.severity] }.inspect}"
      Array(c['diagnostics']).each do |expected|
        found = diagnostics.any? do |d|
          d.code == expected['code'] && d.severity == expected['severity']
        end
        expect(found).to be(true), "#{c['name']}: missing #{expected.inspect}; got #{diagnostics.map { |d| [d.code, d.severity] }.inspect}"
      end
      next unless c.fetch('valid')

      roundtripped = described_class.parse(described_class.serialize(model))
      expect(roundtripped.text_blocks.map(&:text)).to eq(model.text_blocks.map(&:text))
      expect(roundtripped.markers.map { |m| [m.id, m.offset, m.length] })
        .to eq(model.markers.map { |m| [m.id, m.offset, m.length] })
    end
  end

end
