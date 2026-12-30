# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/http'
require 'json'

RSpec.describe Ceradoc::Http::Handler do
  let(:handler) { described_class.new }

  def request(http_method, path, body: nil, headers: {}, handler: self.handler)
    payload = if body.nil?
                body
              else
                (body.is_a?(String) ? body : JSON.generate(body))
              end
    handler.call(
      Ceradoc::Http::Request.new(http_method: http_method, path: path,
                                 headers: headers, body: payload)
    )
  end

  def get(path, headers: {}, handler: self.handler)
    request('GET', path, headers: headers, handler: handler)
  end

  def post(path, body = nil, headers: {}, handler: self.handler, **fields)
    body = fields unless fields.empty?
    request('POST', path, body: body, headers: headers, handler: handler)
  end

  def json(response)
    JSON.parse(response.body)
  end

  describe 'GET /formats' do
    it 'lists every format with its parse and serialize capabilities' do
      response = get('/formats')

      expect(response.status).to eq(200)
      formats = json(response)['formats']
      expect(formats.map { |format| format['name'] }).to include('asciidoc', 'markdown')
      expect(formats.first.keys).to contain_exactly('name', 'parse', 'serialize')
      expect(formats).to include('name' => 'asciidoc', 'parse' => true, 'serialize' => true)
    end
  end

  describe 'GET /version' do
    it 'reports the version, the formats and the native engine' do
      response = get('/version')

      expect(response.status).to eq(200)
      version = json(response)
      expect(version.keys).to contain_exactly('version', 'formats', 'native')
      expect(version['version']).to eq(Ceradoc::VERSION)
      expect(version['formats'].map { |format| format['name'] }).to include('asciidoc', 'markdown')
      expect(version['native']).to eq(Ceradoc::Native.available?)
    end
  end

  describe 'GET /openapi.json' do
    it 'serves the OpenAPI 3.1 description' do
      response = get('/openapi.json')

      expect(response.status).to eq(200)
      document = json(response)
      expect(document['openapi']).to eq('3.1.0')
      expect(document['paths'].keys).to include('/formats', '/version', '/openapi.json',
                                                '/convert', '/parse', '/lint', '/fmt',
                                                '/validate', '/query', '/diff', '/fidelity')
    end
  end

  describe 'POST /convert' do
    it 'converts AsciiDoc to Markdown' do
      response = post('/convert', input: "= Title\n\nHello *world*.\n",
                                  from: 'asciidoc', to: 'markdown')

      expect(response.status).to eq(200)
      expect(json(response)['output']).to include('Hello **world**.')
    end

    it 'accepts format aliases' do
      response = post('/convert', input: "= Title\n\nHello.\n", from: 'adoc', to: 'md')

      expect(response.status).to eq(200)
      expect(json(response)['output']).to include('Hello.')
    end

    it 'honours the serialization options' do
      response = post('/convert', input: "= Title\n\n== Section\n\nBody.\n",
                                  from: 'asciidoc', to: 'html', section_numbers: true)

      expect(response.status).to eq(200)
      expect(json(response)['output']).to include('Section')
    end

    it 'refuses an unregistered format with 422' do
      response = post('/convert', input: '= Title', from: 'nonesuch', to: 'markdown')

      expect(response.status).to eq(422)
      expect(json(response).dig('error', 'code')).to eq('conversion_refused')
      expect(json(response).dig('error', 'message')).to include('nonesuch')
    end
  end

  describe 'POST /parse' do
    it 'returns the CoreModel JSON by default' do
      response = post('/parse', input: "= Title\n\nHello.\n", format: 'asciidoc')

      expect(response.status).to eq(200)
      document = json(response)
      expect(document['type']).to eq('DocumentElement')
      expect(document['title']).to eq('Title')
      expect(document['children']).to be_an(Array)
    end

    it 'returns the format model JSON when asked for it' do
      response = post('/parse', input: "= Title\n\nHello.\n", format: 'asciidoc', model: 'format')

      expect(response.status).to eq(200)
      expect(json(response)).to be_a(Hash)
    end

    it 'rejects an unknown model name with 400' do
      response = post('/parse', input: '= Title', format: 'asciidoc', model: 'nonesuch')

      expect(response.status).to eq(400)
      expect(json(response).dig('error', 'code')).to eq('invalid_request')
      expect(json(response).dig('error', 'message')).to include('core, format')
    end
  end

  describe 'POST /lint' do
    let(:markdown) { "# A\n\n# C\n" }

    it 'lints through the JSON channel' do
      response = post('/lint', input: markdown, format: 'markdown')

      expect(response.status).to eq(200)
      codes = json(response)['diagnostics'].map { |diagnostic| diagnostic['code'] }
      expect(codes).to include('MD025')
    end

    it 'honours only and except' do
      only = post('/lint', input: markdown, format: 'markdown', only: ['MD025'])
      except = post('/lint', input: markdown, format: 'markdown', except: ['MD025'])

      expect(json(only)['diagnostics'].map { |diagnostic| diagnostic['code'] }).to eq(['MD025'])
      expect(json(except)['diagnostics'].map { |diagnostic| diagnostic['code'] })
        .not_to include('MD025')
    end

    it 'applies policy layer YAML documents' do
      layer = "name: quiet\nentries:\n  - matches: MD025\n    policy: suppress\n"
      response = post('/lint', input: markdown, format: 'markdown', policy_layers: [layer])

      expect(response.status).to eq(200)
      expect(json(response)['diagnostics'].map { |diagnostic| diagnostic['code'] })
        .not_to include('MD025')
    end

    it 'refuses an invalid policy layer with 400' do
      response = post('/lint', input: markdown, format: 'markdown',
                               policy_layers: ['entries: ['])

      expect(response.status).to eq(400)
      expect(json(response).dig('error', 'code')).to eq('invalid_request')
    end

    it 'refuses an unregistered format with 422' do
      response = post('/lint', input: markdown, format: 'nonesuch')

      expect(response.status).to eq(422)
      expect(json(response).dig('error', 'code')).to eq('conversion_refused')
    end
  end

  describe 'POST /fmt' do
    it 'canonical-formats Markdown' do
      response = post('/fmt', input: "#   T\n\n\n\n\npara\n", format: 'markdown')

      expect(response.status).to eq(200)
      expect(json(response)['output']).to eq("# T\n\npara\n")
    end

    it 'refuses a format with no formatter with 422' do
      response = post('/fmt', input: "<p>Hello.</p>\n", format: 'html')

      expect(response.status).to eq(422)
      expect(json(response).dig('error', 'message')).to include('no canonical formatter')
    end
  end

  describe 'POST /validate' do
    it 'validates a document' do
      response = post('/validate', input: "# Title\n\nHello.\n", format: 'markdown')

      expect(response.status).to eq(200)
      expect(json(response)).to include(
        'valid' => true, 'error_count' => 0, 'warning_count' => 0,
        'errors' => [], 'warnings' => []
      )
    end
  end

  describe 'POST /query' do
    it 'returns the elements a selector matches' do
      response = post('/query', input: "# T\n\nP1.\n\nP2.\n",
                                format: 'markdown', selector: 'paragraph')

      expect(response.status).to eq(200)
      expect(json(response)['matches']).to eq(['ParagraphBlock: P1.', 'ParagraphBlock: P2.'])
    end
  end

  describe 'POST /diff' do
    it 'reports the semantic changes as the report JSON' do
      response = post('/diff', a: "= Doc\n\nOne.\n\nTwo.\n",
                               b: "= Doc\n\nOne.\n\nTwo changed.\n",
                               from_a: 'asciidoc', from_b: 'asciidoc')

      expect(response.status).to eq(200)
      changes = json(response)['changes']
      expect(changes.length).to eq(1)
      expect(changes.first).to include('kind' => 'changed', 'path' => 'paragraph[2]',
                                       'before' => 'Two.', 'after' => 'Two changed.')
    end

    it 'diffs two documents in different formats' do
      response = post('/diff', a: "= Doc\n\nOne.\n\nTwo.\n",
                               b: "# Doc\n\nOne.\n\nTwo changed.\n",
                               from_a: 'asciidoc', from_b: 'markdown')

      expect(response.status).to eq(200)
      expect(json(response)['changes'])
        .to include(hash_including('kind' => 'changed', 'before' => 'Two.',
                                   'after' => 'Two changed.'))
    end
  end

  describe 'POST /fidelity' do
    it 'reports a lossy conversion as a successful answer with its losses' do
      response = post('/fidelity', input: "= Doc\n\n[NOTE]\n====\nThis is a note.\n====\n\nAfter.\n",
                                   from: 'asciidoc', to: 'markdown')

      expect(response.status).to eq(200)
      report = json(response)
      expect(report).to include('source_format' => 'asciidoc', 'target_format' => 'markdown',
                                'lossless' => false)
      dropped = report['losses'].select { |loss| loss['treatment'] == 'dropped' }
      expect(dropped.map { |loss| loss['element_class'] }).to include('AnnotationBlock')
    end

    it 'reports a lossless conversion as lossless' do
      response = post('/fidelity', input: "= Doc\n\nBody.\n",
                                   from: 'asciidoc', to: 'asciidoc')

      expect(response.status).to eq(200)
      expect(json(response)).to include('lossless' => true, 'losses' => [])
    end
  end

  describe 'request validation' do
    it 'returns 400 for malformed JSON' do
      response = post('/convert', 'not json')

      expect(response.status).to eq(400)
      expect(json(response).dig('error', 'code')).to eq('invalid_request')
      expect(json(response).dig('error', 'message')).to include('invalid JSON')
    end

    it 'returns 400 for a missing required field' do
      response = post('/convert', input: '= Title', from: 'asciidoc')

      expect(response.status).to eq(400)
      expect(json(response).dig('error', 'code')).to eq('invalid_request')
      expect(json(response).dig('error', 'message')).to include('missing required field: to')
    end

    it 'returns 400 for an unknown field' do
      response = post('/convert', input: '= Title', from: 'asciidoc', to: 'markdown',
                                  typo: true)

      expect(response.status).to eq(400)
      expect(json(response).dig('error', 'message')).to include('unknown field: typo')
    end

    it 'returns 400 for a wrong field type' do
      response = post('/convert', input: '= Title', from: 'asciidoc', to: 'markdown',
                                  toc: 'yes')

      expect(response.status).to eq(400)
      expect(json(response).dig('error', 'message')).to include('"toc" must be a boolean')
    end

    it 'returns 400 for a wrong array field type' do
      response = post('/lint', input: '# T', format: 'markdown', only: 'MD025')

      expect(response.status).to eq(400)
      expect(json(response).dig('error', 'message')).to include('"only" must be an array')
    end

    it 'returns 400 for an enum violation' do
      response = post('/convert', input: '= Title', from: 'asciidoc', to: 'markdown',
                                  theme: 'neon')

      expect(response.status).to eq(400)
      expect(json(response).dig('error', 'message')).to include('classic, modern')
    end

    it 'returns 400 for a non-object body' do
      response = post('/convert', '[]')

      expect(response.status).to eq(400)
      expect(json(response).dig('error', 'message')).to include('must be a JSON object')
    end

    it 'returns 400 for an empty body' do
      response = post('/convert', '')

      expect(response.status).to eq(400)
      expect(json(response).dig('error', 'message')).to include('request body is required')
    end
  end

  describe 'routing' do
    it 'returns 404 for an unknown path' do
      response = get('/nonesuch')

      expect(response.status).to eq(404)
      expect(json(response)).to eq(
        'error' => { 'code' => 'not_found', 'message' => 'no endpoint at /nonesuch' }
      )
    end

    it 'returns 405 with the Allow header for the wrong method' do
      response = get('/convert')

      expect(response.status).to eq(405)
      expect(json(response).dig('error', 'code')).to eq('method_not_allowed')
      expect(response.headers['Allow']).to eq('POST')
    end
  end

  describe 'bearer token auth' do
    let(:handler) { described_class.new(token: 's3cret') }

    it 'rejects a request with no Authorization header with 401' do
      response = get('/formats')

      expect(response.status).to eq(401)
      expect(json(response)).to eq(
        'error' => { 'code' => 'unauthorized', 'message' => 'missing or invalid bearer token' }
      )
      expect(response.headers['WWW-Authenticate']).to eq('Bearer')
    end

    it 'rejects a wrong token with 401' do
      response = get('/formats', headers: { 'Authorization' => 'Bearer wrong' })

      expect(response.status).to eq(401)
    end

    it 'rejects a malformed Authorization header with 401' do
      response = get('/formats', headers: { 'Authorization' => 's3cret' })

      expect(response.status).to eq(401)
    end

    it 'accepts the right bearer token' do
      response = get('/formats', headers: { 'Authorization' => 'Bearer s3cret' })

      expect(response.status).to eq(200)
    end

    it 'accepts a case-insensitive bearer scheme' do
      response = get('/formats', headers: { 'Authorization' => 'bearer s3cret' })

      expect(response.status).to eq(200)
    end

    it 'requires the token on the OpenAPI description too' do
      response = get('/openapi.json')

      expect(response.status).to eq(401)
    end
  end

  it 'does not require auth when no token is configured' do
    expect(get('/formats').status).to eq(200)
  end
end
