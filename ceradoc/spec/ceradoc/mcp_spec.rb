# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/mcp'
require 'json'
require 'stringio'

RSpec.describe Ceradoc::Mcp::Server do
  # The tools the server publishes, in `tools/list` order.
  let(:tool_names) { %w[convert parse lint fmt validate query info formats] }

  # Feed the server one message per line and parse every reply line.
  def serve(*lines)
    input = StringIO.new("#{lines.join("\n")}\n")
    output = StringIO.new

    described_class.new(input: input, output: output).run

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

  describe 'the initialize handshake' do
    it 'answers with the protocol version, the tools capability and the server info' do
      response = serve(rpc('initialize', params: { 'protocolVersion' => '2025-06-18' })).first

      expect(response).to eq(
        'jsonrpc' => '2.0',
        'id' => 1,
        'result' => {
          'protocolVersion' => '2025-06-18',
          'capabilities' => { 'tools' => {} },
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
        expect(schema['required']).to eq(schema['properties'].keys)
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
        'formats' => []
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

  describe 'protocol errors' do
    it 'answers an unknown method with -32601' do
      response = serve(rpc('resources/list')).first

      expect(response.dig('error', 'code')).to eq(-32_601)
      expect(response.dig('error', 'message')).to include('resources/list')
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
