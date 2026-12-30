# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'stringio'
require 'tmpdir'
require 'uri'

RSpec.describe Ceradoc::Lsp do
  # ---- framing helpers: the client side of the LSP base protocol ----

  # One framed message, the way an editor writes it: Content-Length
  # header, blank line, JSON body.
  def frame(payload)
    body = JSON.generate(payload)
    "Content-Length: #{body.bytesize}\r\n\r\n#{body}"
  end

  def frames(*payloads)
    payloads.map { |payload| frame(payload) }.join
  end

  # Decode the frames a server wrote, independently of its writer.
  def decode(bytes)
    stream = StringIO.new(bytes)
    messages = []
    while (header = stream.gets)
      match = /\AContent-Length: (\d+)\r\n\z/.match(header)
      expect(match).not_to be_nil
      stream.gets # the blank line
      messages << JSON.parse(stream.read(match[1].to_i))
    end
    messages
  end

  # Run a whole session over StringIO, one framed message per payload.
  # @return [Array(Array<Hash>, Integer)] the decoded server output and
  #   the process exit status
  def serve(*payloads)
    serve_bytes(frames(*payloads))
  end

  def serve_bytes(bytes)
    output = StringIO.new
    status = described_class::Server.new(input: StringIO.new(bytes), output: output).run
    [decode(output.string), status]
  end

  def initialize_request(id = 1)
    { 'jsonrpc' => '2.0', 'id' => id, 'method' => 'initialize',
      'params' => { 'capabilities' => {} } }
  end

  def request(id, method, params)
    { 'jsonrpc' => '2.0', 'id' => id, 'method' => method, 'params' => params }
  end

  def notification(method, params)
    { 'jsonrpc' => '2.0', 'method' => method, 'params' => params }
  end

  def did_open(uri, language_id, text, version: 1)
    notification('textDocument/didOpen',
                 'textDocument' => { 'uri' => uri, 'languageId' => language_id,
                                     'version' => version, 'text' => text })
  end

  def did_change(uri, text, version: 2)
    notification('textDocument/didChange',
                 'textDocument' => { 'uri' => uri, 'version' => version },
                 'contentChanges' => [{ 'text' => text }])
  end

  def document_params(uri)
    { 'textDocument' => { 'uri' => uri } }
  end

  def file_uri(path)
    normalized = path.tr('\\', '/')
    normalized = "/#{normalized}" unless normalized.start_with?('/')
    "file://#{URI::DEFAULT_PARSER.escape(normalized)}"
  end

  def position_params(uri, line, character)
    { 'textDocument' => { 'uri' => uri },
      'position' => { 'line' => line, 'character' => character } }
  end

  def references_params(uri, line, character, include_declaration: false)
    position_params(uri, line, character).merge(
      'context' => { 'includeDeclaration' => include_declaration }
    )
  end

  def rename_params(uri, line, character, new_name)
    position_params(uri, line, character).merge('newName' => new_name)
  end

  def code_action_params(uri, diagnostics: [])
    { 'textDocument' => { 'uri' => uri },
      'range' => { 'start' => { 'line' => 0, 'character' => 0 },
                   'end' => { 'line' => 0, 'character' => 0 } },
      'context' => { 'diagnostics' => diagnostics } }
  end

  # Apply a documentChanges WorkspaceEdit to a uri => text hash, for
  # ASCII test fixtures (positions equal character indices).
  def apply_workspace_edit(texts, workspace_edit)
    result = texts.dup
    workspace_edit['documentChanges'].each do |change|
      uri = change['textDocument']['uri']
      lines = result[uri].lines
      ordered = change['edits'].sort_by do |edit|
        [edit['range']['start']['line'], edit['range']['start']['character']]
      end
      ordered.reverse_each do |edit|
        line_no = edit['range']['start']['line']
        line = lines[line_no]
        start_char = edit['range']['start']['character']
        end_char = edit['range']['end']['character']
        lines[line_no] = line[0...start_char] + edit['newText'] + line[end_char..]
      end
      result[uri] = lines.join
    end
    result
  end

  def published(messages)
    messages.find { |message| message['method'] == 'textDocument/publishDiagnostics' }
  end

  def response(messages, id)
    messages.find { |message| message['id'] == id }
  end

  # ---- protocol lifecycle ----

  describe 'initialize' do
    it 'answers the capabilities and the serverInfo in one framed reply' do
      messages, = serve(initialize_request(7), notification('initialized', {}))

      reply = response(messages, 7)
      expect(reply['jsonrpc']).to eq('2.0')
      expect(reply['result']['capabilities']).to eq(
        'textDocumentSync' => 1,
        'documentFormattingProvider' => true,
        'documentSymbolProvider' => true,
        'definitionProvider' => true,
        'documentLinkProvider' => true,
        'referencesProvider' => true,
        'renameProvider' => { 'prepareProvider' => true },
        'codeActionProvider' => true
      )
      expect(reply['result']['serverInfo']).to eq(
        'name' => 'ceradoc', 'version' => Ceradoc::VERSION
      )
    end

    it 'answers nothing to the initialized notification' do
      messages, = serve(initialize_request(1), notification('initialized', {}))

      expect(messages.map { |message| message['id'] }).to eq([1])
    end

    it 'answers shutdown with a null result and exits 0 on exit' do
      messages, status = serve(initialize_request(1),
                               request(2, 'shutdown', nil),
                               notification('exit', nil))

      expect(messages.last).to eq('jsonrpc' => '2.0', 'id' => 2, 'result' => nil)
      expect(status).to eq(0)
    end

    it 'exits 1 when the client exits without shutting down' do
      _, status = serve(notification('exit', nil))

      expect(status).to eq(1)
    end
  end

  # ---- diagnostics ----

  describe 'textDocument/didOpen, didChange, didClose' do
    let(:uri) { 'file:///tmp/bad.adoc' }
    let(:bad_text) { "intro\n\n== S\n\n==== Skips\n" }
    let(:clean_text) { "= Title\n\n== S\n\ntext\n" }

    it 'publishes the findings of the opened AsciiDoc document' do
      messages, = serve(initialize_request(1), did_open(uri, 'asciidoc', bad_text))

      entry = published(messages)
      expect(entry['params']['uri']).to eq(uri)
      diagnostics = entry['params']['diagnostics']
      expect(diagnostics.map { |d| d['code'] }).to include('ADOC001', 'ADOC002', 'ADOC003')

      finding = diagnostics.find { |d| d['code'] == 'ADOC001' }
      expect(finding).to include('severity' => 2, 'source' => 'ceradoc')
      expect(finding['message']).to include('heading level skips')
      # The ADOC rules carry no line, so the lint channel pins the
      # finding at the top of the document.
      expect(finding['range']).to eq('start' => { 'line' => 0, 'character' => 0 },
                                     'end' => { 'line' => 0, 'character' => 0 })
    end

    it 'publishes exactly the lint LSP channel document for the same findings' do
      messages, = serve(did_open(uri, 'asciidoc', bad_text))

      findings = Ceradoc::Lint.run_text(bad_text, format: :asciidoc, anchor: uri)
      expected = JSON.parse(Ceradoc::Lint::Channel::Lsp.new.emit(findings)).first

      expect(published(messages)['params']).to eq(expected)
    end

    it 'maps an editor language id to its format when the URI has no extension' do
      text = "# A\n\n## B\n\n# C\n"
      messages, = serve(did_open('untitled:Untitled-1', 'markdown', text))

      entry = published(messages)
      expect(entry['params']['uri']).to eq('untitled:Untitled-1')
      expect(entry['params']['diagnostics'].map { |d| d['code'] }).to eq(%w[MD025])
    end

    it 'falls back to the URI extension when the language id says nothing' do
      messages, = serve(did_open('file:///tmp/bad.md', 'plaintext', "# A\n\n# B\n"))

      expect(published(messages)['params']['diagnostics'].map { |d| d['code'] })
        .to eq(%w[MD025])
    end

    it 'replaces the diagnostics on didChange with the findings of the new text' do
      messages, = serve(did_open(uri, 'asciidoc', bad_text),
                        did_change(uri, clean_text))

      published_entries = messages.select do |m|
        m['method'] == 'textDocument/publishDiagnostics'
      end
      expect(published_entries.length).to eq(2)
      expect(published_entries.first['params']['diagnostics']).not_to be_empty
      expect(published_entries.last['params']).to eq(
        'uri' => uri, 'diagnostics' => []
      )
    end

    it 're-publishes the findings on didSave' do
      messages, = serve(did_open(uri, 'asciidoc', bad_text),
                        notification('textDocument/didSave',
                                     'textDocument' => { 'uri' => uri }))

      expect(published(messages)['params']['diagnostics'].map { |d| d['code'] })
        .to include('ADOC001')
    end

    it 'clears the document diagnostics on didClose' do
      messages, = serve(did_open(uri, 'asciidoc', bad_text),
                        notification('textDocument/didClose',
                                     'textDocument' => { 'uri' => uri }))

      entries = messages.select { |m| m['method'] == 'textDocument/publishDiagnostics' }
      expect(entries.last['params']).to eq('uri' => uri, 'diagnostics' => [])
    end

    it 'publishes nothing for a format with no rule set' do
      messages, = serve(did_open('file:///tmp/page.html', 'html', '<p>x</p>'))

      expect(published(messages)['params']).to eq(
        'uri' => 'file:///tmp/page.html', 'diagnostics' => []
      )
    end
  end

  # ---- formatting ----

  describe 'textDocument/formatting' do
    let(:uri) { 'file:///tmp/doc.md' }
    let(:rough_text) { "#  Title\n\n\n\n\ntext   \n" }

    it 'returns one whole-document edit carrying the canonical text' do
      messages, = serve(did_open(uri, 'markdown', rough_text),
                        request(2, 'textDocument/formatting', document_params(uri)))

      edits = response(messages, 2)['result']
      expect(edits.length).to eq(1)
      expect(edits.first['newText'])
        .to eq(Ceradoc::Formatter.format(rough_text, format: :markdown))
      expect(edits.first['range']).to eq(
        'start' => { 'line' => 0, 'character' => 0 },
        'end' => { 'line' => 6, 'character' => 0 }
      )
    end

    it 'returns an empty list when the document is already canonical' do
      canonical = "# Title\n\ntext\n"
      messages, = serve(did_open(uri, 'markdown', canonical),
                        request(2, 'textDocument/formatting', document_params(uri)))

      expect(response(messages, 2)['result']).to eq([])
    end

    it 'formats an AsciiDoc document with the same canonical formatter' do
      rough = "=  Title\n\n\n\n\n==   S  \n\ntext\n"
      messages, = serve(did_open('file:///tmp/doc.adoc', 'asciidoc', rough),
                        request(2, 'textDocument/formatting',
                                document_params('file:///tmp/doc.adoc')))

      expect(response(messages, 2)['result'].first['newText'])
        .to eq(Ceradoc::Formatter.format(rough, format: :asciidoc))
    end

    it 'returns an empty list for a format with no canonical formatter' do
      messages, = serve(did_open('file:///tmp/page.html', 'html', '<p>x</p>'),
                        request(2, 'textDocument/formatting',
                                document_params('file:///tmp/page.html')))

      expect(response(messages, 2)['result']).to eq([])
    end

    it 'returns an empty list for a document the server does not hold' do
      messages, = serve(request(1, 'textDocument/formatting',
                                document_params('file:///tmp/never-opened.md')))

      expect(response(messages, 1)['result']).to eq([])
    end
  end

  # ---- document symbols ----

  describe 'textDocument/documentSymbol' do
    let(:uri) { 'file:///tmp/outline.adoc' }
    let(:text) { "= Title\n\n== One\n\nfirst\n\n=== Sub\n\nsub text\n\n== Two\n\nsecond\n" }

    it 'returns the section outline nested by level with ranges from the source lines' do
      messages, = serve(did_open(uri, 'asciidoc', text),
                        request(2, 'textDocument/documentSymbol', document_params(uri)))

      symbols = response(messages, 2)['result']
      expect(symbols.map { |s| s['name'] }).to eq(%w[One Two])

      one, two = symbols
      expect(one).to include('kind' => 3)
      expect(one['range']).to eq('start' => { 'line' => 2, 'character' => 0 },
                                 'end' => { 'line' => 10, 'character' => 0 })
      expect(one['selectionRange']).to eq('start' => { 'line' => 2, 'character' => 0 },
                                          'end' => { 'line' => 2, 'character' => 6 })
      expect(two['range']).to eq('start' => { 'line' => 10, 'character' => 0 },
                                 'end' => { 'line' => 13, 'character' => 0 })

      expect(one['children'].map { |s| s['name'] }).to eq(%w[Sub])
      sub = one['children'].first
      expect(sub['range']).to eq('start' => { 'line' => 6, 'character' => 0 },
                                 'end' => { 'line' => 10, 'character' => 0 })
      expect(sub['selectionRange']).to eq('start' => { 'line' => 6, 'character' => 0 },
                                          'end' => { 'line' => 6, 'character' => 7 })
      expect(sub).not_to have_key('children')
    end

    it 'nests a flat Markdown outline by heading level with document-wide ranges' do
      md = "# Doc\n\n## One\n\ntext\n\n### Sub\n\nmore\n\n## Two\n\nbody\n"
      messages, = serve(did_open('file:///tmp/outline.md', 'markdown', md),
                        request(1, 'textDocument/documentSymbol',
                                document_params('file:///tmp/outline.md')))

      doc = response(messages, 1)['result'].first
      expect(doc['name']).to eq('Doc')
      expect(doc['children'].map { |s| s['name'] }).to eq(%w[One Two])
      expect(doc['children'].first['children'].map { |s| s['name'] }).to eq(%w[Sub])
      expect(doc['range']).to eq('start' => { 'line' => 0, 'character' => 0 },
                                 'end' => { 'line' => 13, 'character' => 0 })
    end

    it 'returns an empty list for a document the server does not hold' do
      messages, = serve(request(1, 'textDocument/documentSymbol',
                                document_params('file:///tmp/never-opened.adoc')))

      expect(response(messages, 1)['result']).to eq([])
    end
  end

  # ---- navigation: definition ----

  describe 'textDocument/definition' do
    let(:uri) { 'file:///tmp/nav.adoc' }
    let(:text) { "= Title\n\n[[sec-a]]\n== Section A\n\nSee <<sec-a>>.\n" }

    it 'resolves an xref to the anchor line in the same document' do
      messages, = serve(did_open(uri, 'asciidoc', text),
                        request(2, 'textDocument/definition',
                                position_params(uri, 5, 8)))

      expect(response(messages, 2)['result']).to eq(
        'uri' => uri,
        'range' => { 'start' => { 'line' => 2, 'character' => 2 },
                     'end' => { 'line' => 2, 'character' => 7 } }
      )
    end

    it 'resolves a section id the CoreModel generated for a heading' do
      auto_text = "== B\n\nSee xref:_b[] and xref:target[Target].\n\n[[target]]\npara\n"
      messages, = serve(did_open(uri, 'asciidoc', auto_text),
                        request(2, 'textDocument/definition',
                                position_params(uri, 2, 10)))

      result = response(messages, 2)['result']
      expect(result['uri']).to eq(uri)
      expect(result['range']['start']['line']).to eq(0)
    end

    it 'resolves an xref macro to the anchor line' do
      macro_text = "See xref:target[Target].\n\n[[target]]\npara\n"
      messages, = serve(did_open(uri, 'asciidoc', macro_text),
                        request(2, 'textDocument/definition',
                                position_params(uri, 0, 7)))

      result = response(messages, 2)['result']
      expect(result['uri']).to eq(uri)
      expect(result['range']['start']['line']).to eq(2)
      expect(result['range']['start']['character']).to eq(2)
    end

    it 'resolves an xref into a file the document includes' do
      Dir.mktmpdir do |dir|
        main_path = File.join(dir, 'main.adoc')
        part_path = File.join(dir, 'part.adoc')
        File.write(part_path, "[[part-anchor]]\n== Part\n")
        main_uri = file_uri(main_path)
        main_text = "include::part.adoc[]\n\nSee <<part-anchor>>.\n"
        messages, = serve(did_open(main_uri, 'asciidoc', main_text),
                          request(2, 'textDocument/definition',
                                  position_params(main_uri, 2, 8)))

        result = response(messages, 2)['result']
        expect(result['uri']).to eq(file_uri(part_path))
        expect(result['range']['start']['line']).to eq(0)
      end
    end

    it 'resolves a document-qualified xref in another open document' do
      uri_a = 'file:///tmp/docs/a.adoc'
      uri_b = 'file:///tmp/docs/b.adoc'
      text_a = "See xref:b.adoc#sec-b[Section B].\n"
      text_b = "[[sec-b]]\n== Section B\n"
      messages, = serve(did_open(uri_a, 'asciidoc', text_a),
                        did_open(uri_b, 'asciidoc', text_b),
                        request(3, 'textDocument/definition',
                                position_params(uri_a, 0, 14)))

      result = response(messages, 3)['result']
      expect(result['uri']).to eq(uri_b)
      expect(result['range']['start']['line']).to eq(0)
    end

    it 'answers null when the target does not resolve' do
      messages, = serve(did_open(uri, 'asciidoc', "See <<missing>>.\n"),
                        request(2, 'textDocument/definition',
                                position_params(uri, 0, 8)))

      expect(response(messages, 2)['result']).to be_nil
    end

    it 'answers null for a document the server does not hold' do
      messages, = serve(request(2, 'textDocument/definition',
                                position_params('file:///tmp/none.adoc', 0, 0)))

      expect(response(messages, 2)['result']).to be_nil
    end
  end

  # ---- navigation: document links ----

  describe 'textDocument/documentLink' do
    let(:text) do
      "include::part.adoc[]\n\nimage::img/diagram.png[Diagram]\n\n" \
        "link:other.adoc[Other]\n\nlink:https://example.com[Web]\n"
    end

    it 'resolves includes, images and local links against the document directory' do
      Dir.mktmpdir do |dir|
        uri = file_uri(File.join(dir, 'main.adoc'))
        messages, = serve(did_open(uri, 'asciidoc', text),
                          request(2, 'textDocument/documentLink',
                                  document_params(uri)))

        links = response(messages, 2)['result']
        expect(links.map { |link| link['target'] }).to eq(
          [file_uri(File.join(dir, 'part.adoc')),
           file_uri(File.join(dir, 'img', 'diagram.png')),
           file_uri(File.join(dir, 'other.adoc'))]
        )
        expect(links.map { |link| link['range']['start']['line'] }).to eq([0, 2, 4])
        expect(links.first['range']).to eq(
          'start' => { 'line' => 0, 'character' => 0 },
          'end' => { 'line' => 0, 'character' => 20 }
        )
      end
    end

    it 'returns an empty list for a document the server does not hold' do
      messages, = serve(request(2, 'textDocument/documentLink',
                                document_params('file:///tmp/none.adoc')))

      expect(response(messages, 2)['result']).to eq([])
    end
  end

  # ---- navigation: references and rename ----

  describe 'textDocument/references, prepareRename and rename' do
    let(:uri_a) { 'file:///tmp/docs/a.adoc' }
    let(:uri_b) { 'file:///tmp/docs/b.adoc' }
    let(:text_a) { "[[target]]\n== Target\n" }
    let(:text_b) { "See xref:a.adoc#target[] and <<a.adoc#target>>.\n\nAlso <<target>>.\n" }

    it 'lists the xrefs pointing at an anchor across the workspace' do
      messages, = serve(did_open(uri_a, 'asciidoc', text_a),
                        did_open(uri_b, 'asciidoc', text_b),
                        request(3, 'textDocument/references',
                                references_params(uri_a, 0, 3)))

      locations = response(messages, 3)['result']
      expect(locations.length).to eq(3)
      expect(locations.map { |l| l['uri'] }).to all(eq(uri_b))
      expect(locations.map { |l| l['range']['start']['line'] }).to eq([0, 0, 2])
    end

    it 'includes the declaration when the client asks for it' do
      messages, = serve(did_open(uri_a, 'asciidoc', text_a),
                        did_open(uri_b, 'asciidoc', text_b),
                        request(3, 'textDocument/references',
                                references_params(uri_a, 0, 3,
                                                  include_declaration: true)))

      locations = response(messages, 3)['result']
      expect(locations.length).to eq(4)
      declaration = locations.find { |l| l['uri'] == uri_a }
      expect(declaration['range']).to eq(
        'start' => { 'line' => 0, 'character' => 2 },
        'end' => { 'line' => 0, 'character' => 8 }
      )
    end

    it 'answers prepareRename with the anchor range and placeholder' do
      messages, = serve(did_open(uri_a, 'asciidoc', text_a),
                        request(2, 'textDocument/prepareRename',
                                position_params(uri_a, 0, 3)))

      expect(response(messages, 2)['result']).to eq(
        'range' => { 'start' => { 'line' => 0, 'character' => 2 },
                     'end' => { 'line' => 0, 'character' => 8 } },
        'placeholder' => 'target'
      )
    end

    it 'answers prepareRename from a reference with the target name range' do
      messages, = serve(did_open(uri_a, 'asciidoc', text_a),
                        did_open(uri_b, 'asciidoc', text_b),
                        request(3, 'textDocument/prepareRename',
                                position_params(uri_b, 0, 18)))

      expect(response(messages, 3)['result']).to eq(
        'range' => { 'start' => { 'line' => 0, 'character' => 16 },
                     'end' => { 'line' => 0, 'character' => 22 } },
        'placeholder' => 'target'
      )
    end

    it 'renames the anchor and every xref to it across the workspace' do
      messages, = serve(did_open(uri_a, 'asciidoc', text_a),
                        did_open(uri_b, 'asciidoc', text_b),
                        request(3, 'textDocument/rename',
                                rename_params(uri_a, 0, 3, 'renamed')))

      workspace_edit = response(messages, 3)['result']
      changes = workspace_edit['documentChanges']
      expect(changes.map { |change| change['textDocument']['uri'] })
        .to contain_exactly(uri_a, uri_b)

      edited = apply_workspace_edit(
        { uri_a => text_a, uri_b => text_b }, workspace_edit
      )
      expect(edited[uri_a]).to eq("[[renamed]]\n== Target\n")
      expect(edited[uri_b]).to eq(
        "See xref:a.adoc#renamed[] and <<a.adoc#renamed>>.\n\nAlso <<renamed>>.\n"
      )
    end

    it 'renames from a reference in another document' do
      messages, = serve(did_open(uri_a, 'asciidoc', text_a),
                        did_open(uri_b, 'asciidoc', text_b),
                        request(3, 'textDocument/rename',
                                rename_params(uri_b, 0, 18, 'renamed')))

      workspace_edit = response(messages, 3)['result']
      edited = apply_workspace_edit(
        { uri_a => text_a, uri_b => text_b }, workspace_edit
      )
      expect(edited[uri_a]).to include('[[renamed]]')
      expect(edited[uri_b]).to include('xref:a.adoc#renamed[]')
    end

    it 'answers null when the position names no anchor' do
      messages, = serve(did_open(uri_a, 'asciidoc', "plain text\n"),
                        request(2, 'textDocument/prepareRename',
                                position_params(uri_a, 0, 1)),
                        request(3, 'textDocument/rename',
                                rename_params(uri_a, 0, 1, 'renamed')))

      expect(response(messages, 2)['result']).to be_nil
      expect(response(messages, 3)['result']).to be_nil
    end
  end

  # ---- code actions ----

  describe 'textDocument/codeAction' do
    let(:uri) { 'file:///tmp/rough.md' }
    let(:rough_text) { "#  Title\n\n\n\n\ntext   \n" }

    it 'offers the formatter diff as a quick fix for an unformatted document' do
      messages, = serve(did_open(uri, 'markdown', rough_text),
                        request(2, 'textDocument/codeAction',
                                code_action_params(uri)))

      actions = response(messages, 2)['result']
      action = actions.find { |candidate| candidate['title'].include?('Format') }
      expect(action).not_to be_nil
      expect(action['kind']).to eq('quickfix')

      change = action['edit']['documentChanges'].first
      expect(change['textDocument']['uri']).to eq(uri)
      edit = change['edits'].first
      expect(edit['newText'])
        .to eq(Ceradoc::Formatter.format(rough_text, format: :markdown))
      expect(edit['range']).to eq(
        'start' => { 'line' => 0, 'character' => 0 },
        'end' => { 'line' => 6, 'character' => 0 }
      )
    end

    it 'offers no formatter action for a canonical document' do
      messages, = serve(did_open(uri, 'markdown', "# Title\n\ntext\n"),
                        request(2, 'textDocument/codeAction',
                                code_action_params(uri)))

      expect(response(messages, 2)['result']).to eq([])
    end

    it 'returns an empty list for a document the server does not hold' do
      messages, = serve(request(2, 'textDocument/codeAction',
                                code_action_params('file:///tmp/none.md')))

      expect(response(messages, 2)['result']).to eq([])
    end
  end

  # ---- error handling ----

  describe 'malformed input' do
    it 'answers an unknown method with -32601 Method not found' do
      messages, = serve(request(5, 'textDocument/unknownMethod', {}))

      expect(response(messages, 5)).to eq(
        'jsonrpc' => '2.0', 'id' => 5,
        'error' => { 'code' => -32_601,
                     'message' => 'Method not found: textDocument/unknownMethod' }
      )
    end

    it 'answers params that are not an object with -32602 Invalid params' do
      messages, = serve(request(6, 'textDocument/formatting', 'not-an-object'))

      expect(response(messages, 6)['error']['code']).to eq(-32_602)
    end

    it 'skips a garbage frame and keeps serving' do
      messages, = serve_bytes(
        "garbage with no headers\r\n\r\n#{frame(initialize_request(1))}"
      )

      expect(response(messages, 1)['result']['capabilities']).to include(
        'textDocumentSync' => 1
      )
    end

    it 'answers a frame body that is not JSON with -32700 and keeps serving' do
      bad = 'this is not json'
      messages, = serve_bytes(
        "Content-Length: #{bad.bytesize}\r\n\r\n#{bad}" +
        frame(initialize_request(1))
      )

      expect(messages.first['error']['code']).to eq(-32_700)
      expect(messages.first['id']).to be_nil
      expect(response(messages, 1)['result']['capabilities']).to include(
        'textDocumentSync' => 1
      )
    end

    it 'answers a message with no method with -32600 Invalid Request' do
      messages, = serve({ 'jsonrpc' => '2.0', 'id' => 9 })

      expect(response(messages, 9)['error']['code']).to eq(-32_600)
    end
  end

  describe 'the ceradoc lsp command' do
    it 'is a registered CLI command' do
      require 'ceradoc/cli'

      expect(Ceradoc::CLI.commands).to include('lsp')
      expect(Ceradoc::CLI.commands['lsp'].description).to include('Language Server Protocol')
    end
  end
end
