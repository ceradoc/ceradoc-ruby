# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/http'
require 'json'

RSpec.describe Ceradoc::Http::OpenApi do
  let(:document) { described_class.document }
  let(:endpoints) { Ceradoc::Http::Endpoints.all }

  def operations
    document['paths'].flat_map do |path, item|
      item.map { |method, operation| [path, method, operation] }
    end
  end

  def operation_for(path, method)
    document.dig('paths', path, method)
  end

  it 'declares OpenAPI 3.1 with the JSON Schema 2020-12 dialect' do
    expect(document['openapi']).to eq('3.1.0')
    expect(document['jsonSchemaDialect']).to eq('https://json-schema.org/draft/2020-12/schema')
  end

  it 'names the API and its version' do
    expect(document['info']).to include(
      'title' => 'Ceradoc HTTP API',
      'version' => Ceradoc::VERSION
    )
    expect(document['info']['description']).to be_a(String)
  end

  it 'describes every endpoint in the catalogue' do
    listed = operations.map { |path, method, _operation| [method, path] }

    expect(listed).to match_array(
      endpoints.map { |endpoint| [endpoint.http_method.downcase, endpoint.path] }
    )
  end

  it 'gives every operation a unique operationId, summary and description' do
    ids = operations.map { |_path, _method, operation| operation['operationId'] }

    expect(ids.uniq.length).to eq(ids.length)
    expect(ids).to match_array(endpoints.map(&:operation_id))
    operations.each do |_path, _method, operation|
      expect(operation['summary']).to be_a(String)
      expect(operation['summary']).not_to be_empty
      expect(operation['description']).to be_a(String)
      expect(operation['description']).not_to be_empty
      expect(operation['responses']).to be_a(Hash)
    end
  end

  it 'describes the success response of every operation' do
    operations.each do |_path, _method, operation|
      success = operation['responses'][endpoints.find do |endpoint|
        endpoint.operation_id == operation['operationId']
      end.success_status.to_s]

      expect(success).to be_a(Hash)
      expect(success['description']).to be_a(String)
      expect(success.dig('content', 'application/json', 'schema')).to be_a(Hash)
    end
  end

  it 'documents the error envelope on every operation' do
    operations.each do |_path, _method, operation|
      %w[401 500].each do |status|
        schema = operation.dig('responses', status, 'content', 'application/json', 'schema')
        expect(schema).to eq('$ref' => '#/components/schemas/ErrorResponse')
      end
    end
  end

  it 'documents 400 and 422 on the POST operations' do
    endpoints.select(&:request_body?).each do |endpoint|
      operation = operation_for(endpoint.path, endpoint.http_method.downcase)

      expect(operation['responses']).to include('400', '422')
    end
  end

  it 'generates each request body schema from the endpoint request model' do
    endpoints.select(&:request_body?).each do |endpoint|
      operation = operation_for(endpoint.path, endpoint.http_method.downcase)
      body = operation['requestBody']
      schema = body.dig('content', 'application/json', 'schema')

      expect(body['required']).to be(true)
      expect(schema['type']).to eq('object')
      expect(schema['properties'].keys).to eq(endpoint.request.attributes.keys.map(&:to_s))
      expect(schema['required'])
        .to eq(endpoint.request.attributes.select { |_name, attribute|
          attribute.options[:required]
        }.keys.map(&:to_s))
    end
  end

  it 'documents the convert options as typed properties with their enums' do
    properties = operation_for('/convert', 'post')
                 .dig('requestBody', 'content', 'application/json', 'schema', 'properties')

    expect(properties['input']['type']).to eq('string')
    expect(properties['toc']['type']).to eq('boolean')
    expect(properties['toc_levels']['type']).to eq('integer')
    expect(properties['theme']['enum']).to eq(%w[classic modern])
    expect(properties['asset_delivery']['enum']).to eq(%w[embedded external])
    expect(properties['input']['description']).to eq('Source document text')
  end

  it 'generates each model response schema from the response model' do
    endpoints.each do |endpoint|
      next unless endpoint.response.is_a?(Class)

      schema = operation_for(endpoint.path, endpoint.http_method.downcase)
               .dig('responses', endpoint.success_status.to_s, 'content',
                    'application/json', 'schema')

      expect(schema['type']).to eq('object')
      expect(schema['properties'].keys)
        .to eq(endpoint.response.attributes.keys.map(&:to_s))
    end
  end

  it 'describes the error envelope in the components schemas' do
    schema = document.dig('components', 'schemas', 'ErrorResponse')

    expect(schema['type']).to eq('object')
    expect(schema['required']).to eq(['error'])
    expect(schema.dig('properties', 'error', 'properties').keys).to eq(%w[code message])
    expect(schema.dig('properties', 'error', 'required')).to eq(%w[code message])
  end

  it 'declares the bearer security scheme' do
    scheme = document.dig('components', 'securitySchemes', 'bearerAuth')

    expect(scheme).to include('type' => 'http', 'scheme' => 'bearer')
    expect(scheme['description']).to be_a(String)
  end

  it 'applies the security requirement only when the server runs with a token' do
    expect(document['security']).to be_nil
    expect(described_class.document(security: true)['security'])
      .to eq([{ 'bearerAuth' => [] }])
  end

  it 'serves the same document at /openapi.json, reflecting the token setting' do
    handler = Ceradoc::Http::Handler.new(token: 'secret')
    response = handler.call(
      Ceradoc::Http::Request.new(http_method: 'GET', path: '/openapi.json',
                                 headers: { 'Authorization' => 'Bearer secret' })
    )

    expect(response.status).to eq(200)
    served = JSON.parse(response.body)
    expect(served).to eq(described_class.document(security: true))
  end

  it 'uses only JSON Schema 2020-12 keywords the OpenAPI 3.1 dialect allows' do
    allowed_types = %w[string object array boolean integer number]
    walk = lambda do |schema, path|
      expect(allowed_types).to include(schema['type']), "#{path}: #{schema['type']}" if schema['type']
      if schema['required']
        expect(schema['required']).to all(be_a(String)), path
        expect(schema['required']).not_to be_empty, path
      end
      expect(schema['enum']).to all(be_a(String)), path if schema['enum']
      expect(schema['description']).to be_a(String), path if schema['description']
      if schema['type'] == 'array'
        expect(schema['items']).to be_a(Hash), path
        walk.call(schema['items'], "#{path}.items")
      end
      if schema['properties']
        expect(schema['type']).to eq('object'), path
        schema['properties'].each { |name, child| walk.call(child, "#{path}.#{name}") }
      end
      if schema['$ref']
        target = schema['$ref'].delete_prefix('#/').split('/')
        expect(document.dig(*target)).not_to be_nil, path
      end
    end

    operations.each do |path, method, operation|
      request_schema = operation.dig('requestBody', 'content', 'application/json', 'schema')
      walk.call(request_schema, "#{method} #{path} request") if request_schema
      operation['responses'].each do |status, response|
        schema = response.dig('content', 'application/json', 'schema')
        walk.call(schema, "#{method} #{path} #{status}") if schema
      end
    end
    document['components']['schemas'].each { |name, schema| walk.call(schema, name) }
  end
end
