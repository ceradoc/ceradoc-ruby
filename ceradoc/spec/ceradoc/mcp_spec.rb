# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/mcp'
require 'json'
require 'stringio'
require 'tmpdir'
require 'uri'

RSpec.describe Ceradoc::Mcp::Server do
  # The tools the server publishes, in `tools/list` order.
  let(:tool_names) { %w[convert parse lint fmt validate query info formats diff fidelity version] }

  # Feed the server one message per line and parse every reply line.
  def serve(*lines, roots: nil)
    input = StringIO.new("#{lines.join("\n")}\n")
    output = StringIO.new

    described_class.new(input: input, output: output, roots: roots).run

    output.string.each_line.map { |line| JSON.parse(line) }
  end

  # One JSON-RPC message; id: nil sends a notification (no reply).
  def rpc(method, params: nil, id: 1)
    message = { 'jsonrpc' => '2.0', 'method' => method }
    message['params'] = params unless params.nil?
    message['id'] = id unless id.nil?
    JSON.generate(message)
  end

  def call_tool(name, arguments)
    serve(rpc('tools/call', params: { 'name' => name, 'arguments' => arguments })).first
  end

  def text_of(response)
    response.dig('result', 'content').first['text']
  end

  # The text of every content block of a tool result, in order.
  def blocks_of(response)
    response.dig('result', 'content').map { |block| block['text'] }
  end

  describe 'the initialize handshake' do
    it 'answers with the protocol version, the tool, resource and prompt capabilities and the server info' do
      response = serve(rpc('initialize', params: { 'protocolVersion' => '2025-06-18' })).first

      expect(response).to eq(
        'jsonrpc' => '2.0',
        'id' => 1,
        'result' => {
          'protocolVersion' => '2025-06-18',
          'capabilities' => { 'tools' => {}, 'resources' => {}, 'prompts' => {} },
          'serverInfo' => { 'name' => 'ceradoc', 'version' => Ceradoc::VERSION }
        }
      )
    end

    it 'reports the revision it speaks when the client names none' do
      response = serve(rpc('initialize', params: {})).first

      expect(response.dig('result', 'protocolVersion')).to eq('2025-06-18')
    end

    it 'settles on its own revision when the client asks for one it does not speak' do
      response = serve(rpc('initialize', params: { 'protocolVersion' => '1999-01-01' })).first

      expect(response.dig('result', 'protocolVersion')).to eq('2025-06-18')
    end
  end

  describe 'ping' do
    it 'answers with an empty result' do
      expect(serve(rpc('ping'))).to eq([{ 'jsonrpc' => '2.0', 'id' => 1, 'result' => {} }])
    end
  end

  describe 'notifications' do
    it 'never answers notifications/initialized' do
      responses = serve(rpc('notifications/initialized', id: nil), rpc('ping'))

      expect(responses.length).to eq(1)
      expect(responses.first).to eq('jsonrpc' => '2.0', 'id' => 1, 'result' => {})
    end

    it 'never answers a request that carries no id' do
      expect(serve(rpc('tools/list', id: nil))).to eq([])
    end
  end

  describe 'tools/list' do
    it 'lists every tool with its description and input schema' do
      tools = serve(rpc('tools/list')).first.dig('result', 'tools')

      expect(tools.map { |tool| tool['name'] }).to eq(tool_names)
      tools.each do |tool|
        expect(tool['description']).to be_a(String)
        expect(tool['description']).not_to be_empty

        schema = tool['inputSchema']
        expect(schema['type']).to eq('object')
        expect(schema['properties']).to be_a(Hash)
        expect(schema['properties'].keys & schema['required']).to eq(schema['required'])
      end
    end

    it 'declares the arguments each tool takes' do
      properties = serve(rpc('tools/list')).first.dig('result', 'tools')
                                           .to_h { |tool| [tool['name'], tool['inputSchema']['properties'].keys] }

      expect(properties).to eq(
        'convert' => %w[text from to],
        'parse' => %w[text format],
        'lint' => %w[text format],
        'fmt' => %w[text format],
        'validate' => %w[text format],
        'query' => %w[text format selector],
        'info' => %w[text format],
        'formats' => [],
        'diff' => %w[a b from_a from_b format],
        'fidelity' => %w[text from to],
        'version' => []
      )
    end

    it 'requires every argument except the ones a tool declares optional' do
      required = serve(rpc('tools/list')).first.dig('result', 'tools')
                                         .to_h { |tool| [tool['name'], tool['inputSchema']['required']] }

      expect(required).to eq(
        'convert' => %w[text from to],
        'parse' => %w[text format],
        'lint' => %w[text format],
        'fmt' => %w[text format],
        'validate' => %w[text format],
        'query' => %w[text format selector],
        'info' => %w[text format],
        'formats' => [],
        'diff' => %w[a b],
        'fidelity' => %w[text from to],
        'version' => []
      )
    end
  end

  describe 'tools/call' do
    it 'converts AsciiDoc to Markdown' do
      response = call_tool('convert', { 'text' => "= Title\n\nHello *world*.\n",
                                        'from' => 'asciidoc', 'to' => 'markdown' })

      expect(response.dig('result', 'isError')).to be(false)
      expect(text_of(response)).to include('Hello **world**.')
    end

    it 'accepts a format alias' do
      response = call_tool('convert', { 'text' => "= Title\n\nHello.\n",
                                        'from' => 'adoc', 'to' => 'md' })

      expect(response.dig('result', 'isError')).to be(false)
      expect(text_of(response)).to include('Hello.')
    end

    it 'parses text into the CoreModel JSON' do
      response = call_tool('parse', { 'text' => "= Title\n\nHello.\n", 'format' => 'asciidoc' })
      document = JSON.parse(text_of(response))

      expect(document['type']).to eq('DocumentElement')
      expect(document['title']).to eq('Title')
      expect(document['children']).to be_an(Array)
    end

    it 'lints Markdown through the JSON channel' do
      response = call_tool('lint', { 'text' => "# A\n\n# C\n", 'format' => 'markdown' })
      diagnostics = JSON.parse(text_of(response))['diagnostics']

      expect(diagnostics.map { |diagnostic| diagnostic['code'] }).to include('MD025')
    end

    it 'canonical-formats Markdown' do
      response = call_tool('fmt', { 'text' => "#   T\n\n\n\n\npara\n", 'format' => 'markdown' })

      expect(text_of(response)).to eq("# T\n\npara\n")
    end

    it 'validates a document' do
      response = call_tool('validate', { 'text' => "# Title\n\nHello.\n", 'format' => 'markdown' })

      expect(JSON.parse(text_of(response))).to include('valid' => true, 'errors' => [])
    end

    it 'queries the elements a selector matches' do
      response = call_tool('query', { 'text' => "# T\n\nP1.\n\nP2.\n",
                                      'format' => 'markdown', 'selector' => 'paragraph' })
      matches = JSON.parse(text_of(response))

      expect(matches).to eq(['ParagraphBlock: P1.', 'ParagraphBlock: P2.'])
    end

    it 'reports document information' do
      response = call_tool('info', { 'text' => "# T\n\nP.\n", 'format' => 'markdown' })
      info = JSON.parse(text_of(response))

      expect(info).to include('format' => 'markdown', 'title' => 'T', 'lines' => 3)
      expect(info['element_counts']).to include('paragraph' => 1)
    end

    it 'lists the formats of this install' do
      response = call_tool('formats', {})
      formats = JSON.parse(text_of(response))['formats']

      expect(formats.map { |format| format['name'] }).to include('asciidoc', 'markdown')
      expect(formats.first.keys).to contain_exactly('name', 'parse', 'serialize')
    end

    it 'diffs two documents into a summary line and the report JSON' do
      response = call_tool('diff', { 'a' => "= Doc\n\nOne.\n\nTwo.\n",
                                     'b' => "= Doc\n\nOne.\n\nTwo changed.\n",
                                     'from_a' => 'asciidoc', 'from_b' => 'asciidoc' })

      expect(response.dig('result', 'isError')).to be(false)
      expect(blocks_of(response).length).to eq(2)
      expect(blocks_of(response).first).to eq('1 change: 0 added, 0 removed, 1 changed, 0 moved')

      changes = JSON.parse(blocks_of(response).last)['changes']
      expect(changes.length).to eq(1)
      expect(changes.first).to include('kind' => 'changed', 'path' => 'paragraph[2]',
                                       'before' => 'Two.', 'after' => 'Two changed.')
    end

    it 'diffs two documents in different formats' do
      response = call_tool('diff', { 'a' => "= Doc\n\nOne.\n\nTwo.\n",
                                     'b' => "# Doc\n\nOne.\n\nTwo changed.\n",
                                     'from_a' => 'asciidoc', 'from_b' => 'markdown' })

      expect(response.dig('result', 'isError')).to be(false)
      expect(JSON.parse(blocks_of(response).last)['changes'])
        .to include(hash_including('kind' => 'changed', 'before' => 'Two.', 'after' => 'Two changed.'))
    end

    it 'reports no changes between semantically equal documents' do
      response = call_tool('diff', { 'a' => "= Doc\n\nBody.\n",
                                     'b' => "= Doc\n\n\n\n\nBody.\n",
                                     'from_a' => 'asciidoc', 'from_b' => 'asciidoc',
                                     'format' => 'text' })

      expect(response.dig('result', 'isError')).to be(false)
      expect(blocks_of(response)).to eq(['0 changes: 0 added, 0 removed, 0 changed, 0 moved'])
    end

    it 'renders the diff as the text-channel lines when format is text' do
      response = call_tool('diff', { 'a' => "= Doc\n\nOne.\n\nTwo.\n",
                                     'b' => "= Doc\n\nOne.\n\nTwo changed.\n",
                                     'from_a' => 'asciidoc', 'from_b' => 'asciidoc',
                                     'format' => 'text' })

      expect(blocks_of(response).last).to eq('~ paragraph[2]: "Two." → "Two changed."')
    end

    it 'rejects a mistyped optional argument of diff with -32602' do
      response = call_tool('diff', { 'a' => "= Doc\n", 'b' => "= Doc\n", 'from_a' => 42 })

      expect(response.dig('error', 'code')).to eq(-32_602)
    end

    it 'answers a diff without formats as a tool error' do
      response = call_tool('diff', { 'a' => "= Doc\n", 'b' => "= Doc\n" })

      expect(response.dig('result', 'isError')).to be(true)
      expect(text_of(response)).to include('from_a/from_b')
    end

    it 'reports a lossy conversion as a successful answer with its losses' do
      response = call_tool('fidelity', { 'text' => "= Doc\n\n[NOTE]\n====\nThis is a note.\n====\n\nAfter.\n",
                                         'from' => 'asciidoc', 'to' => 'markdown' })

      expect(response.dig('result', 'isError')).to be(false)
      report = JSON.parse(text_of(response))
      expect(report).to include('source_format' => 'asciidoc', 'target_format' => 'markdown',
                                'lossless' => false)
      dropped = report['losses'].select { |loss| loss['treatment'] == 'dropped' }
      expect(dropped.map { |loss| loss['element_class'] }).to include('AnnotationBlock')
      expect(report['summary']).to include('dropped' => dropped.length,
                                           'total' => report['losses'].length)
    end

    it 'reports a lossless conversion as lossless' do
      response = call_tool('fidelity', { 'text' => "= Doc\n\nBody.\n",
                                         'from' => 'asciidoc', 'to' => 'asciidoc' })

      expect(response.dig('result', 'isError')).to be(false)
      expect(JSON.parse(text_of(response))).to include('lossless' => true, 'losses' => [])
    end

    it 'carries the note of a conversion whose output cannot be re-parsed' do
      response = call_tool('fidelity', { 'text' => "= Doc\n\nBody.\n",
                                         'from' => 'asciidoc', 'to' => 'mirror_json' })

      expect(response.dig('result', 'isError')).to be(false)
      report = JSON.parse(text_of(response))
      expect(report['lossless']).to be_nil
      expect(report['note']).to include('mirror_json')
    end

    it 'answers a conversion that cannot be performed with a tool error' do
      response = call_tool('fidelity', { 'text' => "= Doc\n", 'from' => 'no_such_format', 'to' => 'markdown' })

      expect(response.dig('result', 'isError')).to be(true)
      expect(text_of(response)).to include('no_such_format')
    end

    it 'reports the version, the formats and the native engine' do
      response = call_tool('version', {})
      version = JSON.parse(text_of(response))

      expect(response.dig('result', 'isError')).to be(false)
      expect(version.keys).to contain_exactly('version', 'formats', 'native')
      expect(version['version']).to eq(Ceradoc::VERSION)
      expect(version['formats'].map { |format| format['name'] }).to include('asciidoc', 'markdown')
      expect(version['native']).to eq(Ceradoc::Native.available?)
    end

    it 'answers an unknown tool with a tool error' do
      response = call_tool('no_such_tool', {})

      expect(response.dig('result', 'isError')).to be(true)
      expect(response.key?('error')).to be(false)
      expect(text_of(response)).to include('no_such_tool')
    end

    it 'answers a document failure with a tool error, not a protocol error' do
      response = call_tool('parse', { 'text' => "x\n", 'format' => 'no_such_format' })

      expect(response.dig('result', 'isError')).to be(true)
      expect(text_of(response)).to include('no_such_format')
    end

    it 'answers a tool that cannot serve the request with a tool error' do
      response = call_tool('fmt', { 'text' => "<p>Hello.</p>\n", 'format' => 'html' })

      expect(response.dig('result', 'isError')).to be(true)
      expect(text_of(response)).to include('no canonical formatter')
    end

    it 'rejects a missing argument with -32602' do
      response = call_tool('convert', { 'text' => "= T\n", 'from' => 'asciidoc' })

      expect(response.dig('error', 'code')).to eq(-32_602)
      expect(response.dig('error', 'message')).to include('"to"')
    end

    it 'rejects a mistyped argument with -32602' do
      response = call_tool('parse', { 'text' => 42, 'format' => 'markdown' })

      expect(response.dig('error', 'code')).to eq(-32_602)
    end

    it 'rejects a missing tool name with -32602' do
      response = serve(rpc('tools/call', params: { 'arguments' => {} })).first

      expect(response.dig('error', 'code')).to eq(-32_602)
    end

    it 'rejects non-object arguments with -32602' do
      response = serve(rpc('tools/call', params: { 'name' => 'formats', 'arguments' => 'none' })).first

      expect(response.dig('error', 'code')).to eq(-32_602)
    end
  end

  describe 'resources/list' do
    it 'lists the formats resource and the reference docs pages' do
      resources = serve(rpc('resources/list')).first.dig('result', 'resources')

      formats = resources.find { |resource| resource['uri'] == 'ceradoc://formats' }
      expect(formats).to include('name' => 'formats', 'mimeType' => 'application/json')
      expect(formats['description']).to be_a(String)
      expect(formats['description']).not_to be_empty

      docs = resources.find { |resource| resource['uri'] == 'ceradoc://docs/mcp' }
      expect(docs).to include('name' => 'mcp', 'mimeType' => 'text/asciidoc')
      expect(resources.map { |resource| resource['uri'] }).to include('ceradoc://docs/cli-commands')

      resources.each do |resource|
        expect(resource.keys).to contain_exactly('uri', 'name', 'description', 'mimeType')
        expect(resource['description']).not_to be_empty
      end
    end
  end

  describe 'resources/templates/list' do
    it 'lists the docs and document URI templates' do
      templates = serve(rpc('resources/templates/list')).first.dig('result', 'resourceTemplates')

      expect(templates.map { |template| template['uriTemplate'] }).to eq(
        %w[ceradoc://docs/{page} ceradoc://document/{path}]
      )
      expect(templates.map { |template| template['name'] }).to eq(%w[docs document])
      templates.each do |template|
        expect(template['description']).to be_a(String)
        expect(template['description']).not_to be_empty
      end
    end
  end

  describe 'resources/read' do
    def read_resource(uri, roots: nil)
      serve(rpc('resources/read', params: { 'uri' => uri }), roots: roots).first
    end

    it 'reads the format catalogue' do
      response = read_resource('ceradoc://formats')
      contents = response.dig('result', 'contents')

      expect(contents.length).to eq(1)
      expect(contents.first).to include('uri' => 'ceradoc://formats',
                                        'mimeType' => 'application/json')

      formats = JSON.parse(contents.first['text'])['formats']
      asciidoc = formats.find { |format| format['name'] == 'asciidoc' }
      expect(asciidoc).to include('parse' => true, 'serialize' => true)
      expect(asciidoc['extensions']).to include('.adoc')
      expect(formats.map { |format| format['name'] }).to include('markdown')
    end

    it 'reads a reference docs page as its source text' do
      response = read_resource('ceradoc://docs/mcp')
      content = response.dig('result', 'contents').first

      expect(content).to include('uri' => 'ceradoc://docs/mcp', 'mimeType' => 'text/asciidoc')
      expect(content['text']).to include('= MCP Server')
    end

    it 'reads a Markdown reference docs page with its MIME type' do
      response = read_resource('ceradoc://docs/known-failures-triage')
      content = response.dig('result', 'contents').first

      expect(content).to include('uri' => 'ceradoc://docs/known-failures-triage',
                                 'mimeType' => 'text/markdown')
      expect(content['text']).to include('# Known-failure triage notes')
    end

    it 'answers an unknown docs page with -32002' do
      response = read_resource('ceradoc://docs/no-such-page')

      expect(response.dig('error', 'code')).to eq(-32_002)
      expect(response.dig('error', 'message')).to include('ceradoc://docs/no-such-page')
    end

    it 'answers an unknown resource with -32002' do
      response = read_resource('ceradoc://bogus')

      expect(response.dig('error', 'code')).to eq(-32_002)
      expect(response.dig('error', 'message')).to include('ceradoc://bogus')
    end

    it 'rejects a missing uri with -32602' do
      response = serve(rpc('resources/read', params: {})).first

      expect(response.dig('error', 'code')).to eq(-32_602)
      expect(response.dig('error', 'message')).to include('"uri"')
    end

    it 'rejects a mistyped uri with -32602' do
      response = serve(rpc('resources/read', params: { 'uri' => 42 })).first

      expect(response.dig('error', 'code')).to eq(-32_602)
    end

    context 'with a document root' do
      def with_document_root(&)
        Dir.mktmpdir('ceradoc-mcp-document', &)
      end

      def document_uri(path)
        "ceradoc://document/#{URI.encode_uri_component(path)}"
      end

      it 'reads a relative path as the CoreModel JSON' do
        with_document_root do |root|
          File.write(File.join(root, 'sample.adoc'), "= Title\n\nHello.\n")

          response = read_resource('ceradoc://document/sample.adoc', roots: [root])
          content = response.dig('result', 'contents').first

          expect(content).to include('uri' => 'ceradoc://document/sample.adoc',
                                     'mimeType' => 'application/json')
          document = JSON.parse(content['text'])
          expect(document['type']).to eq('DocumentElement')
          expect(document['title']).to eq('Title')
        end
      end

      it 'reads a URL-encoded absolute path inside a root' do
        with_document_root do |root|
          path = File.join(root, 'with space.adoc')
          File.write(path, "= Spaced\n\nBody.\n")

          response = read_resource(document_uri(path), roots: [root])
          content = response.dig('result', 'contents').first

          expect(content['uri']).to eq(document_uri(path))
          expect(JSON.parse(content['text'])['title']).to eq('Spaced')
        end
      end

      it 'answers a path outside the allowed roots with -32002' do
        with_document_root do |root|
          Dir.mktmpdir('ceradoc-mcp-outside') do |outside|
            File.write(File.join(outside, 'secret.adoc'), "= Secret\n")

            response = read_resource(document_uri(File.join(outside, 'secret.adoc')),
                                     roots: [root])

            expect(response.dig('error', 'code')).to eq(-32_002)
            expect(response.dig('error', 'message')).to include('Resource not found')
          end
        end
      end

      it 'answers a symlink escaping the allowed roots with -32002' do
        with_document_root do |root|
          Dir.mktmpdir('ceradoc-mcp-outside') do |outside|
            target = File.join(outside, 'secret.adoc')
            File.write(target, "= Secret\n")
            File.symlink(target, File.join(root, 'link.adoc'))

            response = read_resource('ceradoc://document/link.adoc', roots: [root])

            expect(response.dig('error', 'code')).to eq(-32_002)
          end
        end
      end

      it 'answers a missing document with -32002' do
        with_document_root do |root|
          response = read_resource('ceradoc://document/missing.adoc', roots: [root])

          expect(response.dig('error', 'code')).to eq(-32_002)
          expect(response.dig('error', 'message')).to include('ceradoc://document/missing.adoc')
        end
      end
    end
  end

  describe 'prompts/list' do
    it 'lists each workflow prompt with its arguments' do
      prompts = serve(rpc('prompts/list')).first.dig('result', 'prompts')

      expect(prompts.map { |prompt| prompt['name'] }).to eq(
        %w[convert-document review-diff lint-and-fix]
      )
      expect(prompts.to_h { |prompt| [prompt['name'], prompt['arguments'].map { |arg| arg['name'] }] }).to eq(
        'convert-document' => %w[input to],
        'review-diff' => %w[old new],
        'lint-and-fix' => %w[document]
      )
      prompts.each do |prompt|
        expect(prompt['description']).to be_a(String)
        expect(prompt['description']).not_to be_empty
        prompt['arguments'].each do |argument|
          expect(argument).to include('required' => true)
          expect(argument['description']).not_to be_empty
        end
      end
    end
  end

  describe 'prompts/get' do
    def get_prompt(name, arguments)
      serve(rpc('prompts/get', params: { 'name' => name, 'arguments' => arguments })).first
    end

    def prompt_text(response)
      response.dig('result', 'messages').first.dig('content', 'text')
    end

    it 'renders convert-document' do
      response = get_prompt('convert-document', { 'input' => "= Title\n\nHello.\n", 'to' => 'markdown' })

      expect(response.dig('result', 'description')).to include('Convert')
      message = response.dig('result', 'messages').first
      expect(message).to include('role' => 'user')
      expect(message.dig('content', 'type')).to eq('text')
      expect(prompt_text(response)).to include('= Title', 'markdown', '`convert`', '`fidelity`')
    end

    it 'renders review-diff' do
      response = get_prompt('review-diff', { 'old' => "= Doc\n\nOld.\n", 'new' => "= Doc\n\nNew.\n" })

      expect(response.dig('result', 'description')).to include('Review')
      expect(prompt_text(response)).to include('Old.', 'New.', '`diff`', '`fidelity`')
    end

    it 'renders lint-and-fix' do
      response = get_prompt('lint-and-fix', { 'document' => "# T\n\nBody.\n" })

      expect(response.dig('result', 'description')).to include('Lint')
      expect(prompt_text(response)).to include('# T', '`lint`', '`fmt`')
    end

    it 'answers an unknown prompt with -32602' do
      response = get_prompt('no-such-prompt', {})

      expect(response.dig('error', 'code')).to eq(-32_602)
      expect(response.dig('error', 'message')).to include('no-such-prompt')
    end

    it 'rejects a missing required argument with -32602' do
      response = get_prompt('convert-document', { 'input' => "= T\n" })

      expect(response.dig('error', 'code')).to eq(-32_602)
      expect(response.dig('error', 'message')).to include('"to"')
    end

    it 'rejects a mistyped argument with -32602' do
      response = get_prompt('lint-and-fix', { 'document' => 42 })

      expect(response.dig('error', 'code')).to eq(-32_602)
    end

    it 'rejects a missing prompt name with -32602' do
      response = serve(rpc('prompts/get', params: { 'arguments' => {} })).first

      expect(response.dig('error', 'code')).to eq(-32_602)
      expect(response.dig('error', 'message')).to include('"name"')
    end

    it 'rejects non-object arguments with -32602' do
      response = serve(rpc('prompts/get', params: { 'name' => 'lint-and-fix', 'arguments' => 'none' })).first

      expect(response.dig('error', 'code')).to eq(-32_602)
    end
  end

  describe 'protocol errors' do
    it 'answers an unknown method with -32601' do
      response = serve(rpc('sampling/createMessage')).first

      expect(response.dig('error', 'code')).to eq(-32_601)
      expect(response.dig('error', 'message')).to include('sampling/createMessage')
    end

    it 'answers a line that is not JSON with -32700 and keeps serving' do
      responses = serve('{not json', rpc('ping', id: 7))

      expect(responses.length).to eq(2)
      expect(responses.first['jsonrpc']).to eq('2.0')
      expect(responses.first['id']).to be_nil
      expect(responses.first.dig('error', 'code')).to eq(-32_700)
      expect(responses.first.dig('error', 'message')).to match(/Parse error/)
      expect(responses.last).to eq('jsonrpc' => '2.0', 'id' => 7, 'result' => {})
    end

    it 'answers a message that is not a JSON-RPC object with -32600' do
      expect(serve('[1, 2]').first.dig('error', 'code')).to eq(-32_600)
      expect(serve(rpc('ping').sub('"jsonrpc":"2.0",', '')).first.dig('error', 'code')).to eq(-32_600)
    end

    it 'answers non-object params with -32602' do
      response = serve(rpc('tools/list', params: 'all')).first

      expect(response.dig('error', 'code')).to eq(-32_602)
    end

    it 'ignores blank lines' do
      responses = serve('', "   \n", rpc('ping'))

      expect(responses.length).to eq(1)
    end
  end
end
