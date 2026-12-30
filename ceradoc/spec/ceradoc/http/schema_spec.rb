# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/http'

RSpec.describe Ceradoc::Http::Schema do
  describe '.json_schema' do
    it 'maps scalar, collection and enum attributes to JSON Schema' do
      schema = described_class.json_schema(Ceradoc::Http::Protocol::ConvertRequest)

      expect(schema['type']).to eq('object')
      expect(schema['required']).to eq(%w[input from to])
      expect(schema['properties']['input']).to eq(
        'type' => 'string', 'description' => 'Source document text'
      )
      expect(schema['properties']['toc']).to eq(
        'type' => 'boolean', 'description' => 'Include a table of contents'
      )
      expect(schema['properties']['toc_levels']['type']).to eq('integer')
      expect(schema['properties']['theme']).to eq(
        'type' => 'string', 'enum' => %w[classic modern], 'description' => 'HTML theme'
      )
    end

    it 'maps a collection attribute to an array of its item type' do
      schema = described_class.json_schema(Ceradoc::Http::Protocol::LintRequest)

      expect(schema['properties']['only']).to eq(
        'type' => 'array', 'items' => { 'type' => 'string' },
        'description' => 'Run only these rule ids'
      )
    end

    it 'maps a nested model attribute to an inline object schema' do
      schema = described_class.json_schema(Ceradoc::Http::Protocol::FormatsResponse)

      items = schema.dig('properties', 'formats', 'items')
      expect(items['type']).to eq('object')
      expect(items['properties'].keys).to eq(%w[name parse serialize])
      expect(items['required']).to eq(%w[name parse serialize])
    end
  end

  describe '.validate!' do
    it 'accepts a body matching the model' do
      body = { 'input' => '= Title', 'from' => 'asciidoc', 'to' => 'markdown',
               'toc' => true, 'toc_levels' => 2, 'theme' => 'classic' }

      expect { described_class.validate!(body, Ceradoc::Http::Protocol::ConvertRequest) }
        .not_to raise_error
    end

    it 'rejects a non-object body' do
      expect { described_class.validate!([], Ceradoc::Http::Protocol::ConvertRequest) }
        .to raise_error(Ceradoc::Http::BadRequest, /JSON object/)
    end

    it 'rejects an unknown field' do
      body = { 'input' => '= T', 'from' => 'asciidoc', 'to' => 'markdown', 'bogus' => 1 }

      expect { described_class.validate!(body, Ceradoc::Http::Protocol::ConvertRequest) }
        .to raise_error(Ceradoc::Http::BadRequest, /unknown field: bogus/)
    end

    it 'rejects a missing required field' do
      expect do
        described_class.validate!({ 'input' => '= T' },
                                  Ceradoc::Http::Protocol::ConvertRequest)
      end
        .to raise_error(Ceradoc::Http::BadRequest, /missing required field: from/)
    end

    it 'rejects a wrong scalar type' do
      body = { 'input' => '= T', 'from' => 'asciidoc', 'to' => 'markdown', 'toc' => 'yes' }

      expect { described_class.validate!(body, Ceradoc::Http::Protocol::ConvertRequest) }
        .to raise_error(Ceradoc::Http::BadRequest, /"toc" must be a boolean/)
    end

    it 'rejects a wrong integer type' do
      body = { 'input' => '= T', 'from' => 'asciidoc', 'to' => 'markdown', 'toc_levels' => 1.5 }

      expect { described_class.validate!(body, Ceradoc::Http::Protocol::ConvertRequest) }
        .to raise_error(Ceradoc::Http::BadRequest, /"toc_levels" must be an integer/)
    end

    it 'rejects a wrong array type' do
      body = { 'input' => '# T', 'format' => 'markdown', 'only' => 'MD025' }

      expect { described_class.validate!(body, Ceradoc::Http::Protocol::LintRequest) }
        .to raise_error(Ceradoc::Http::BadRequest, /"only" must be an array/)
    end

    it 'rejects a wrong array item type' do
      body = { 'input' => '# T', 'format' => 'markdown', 'only' => [1] }

      expect { described_class.validate!(body, Ceradoc::Http::Protocol::LintRequest) }
        .to raise_error(Ceradoc::Http::BadRequest, /"only\[\]" must be a string/)
    end

    it 'rejects an enum violation' do
      body = { 'input' => '= T', 'from' => 'asciidoc', 'to' => 'markdown', 'theme' => 'neon' }

      expect { described_class.validate!(body, Ceradoc::Http::Protocol::ConvertRequest) }
        .to raise_error(Ceradoc::Http::BadRequest, /must be one of: classic, modern/)
    end
  end

  it 'loads a validated body into the declared lutaml model' do
    body = { 'input' => '= Title', 'from' => 'asciidoc', 'to' => 'markdown',
             'toc' => true, 'theme' => 'modern' }
    described_class.validate!(body, Ceradoc::Http::Protocol::ConvertRequest)
    request = Ceradoc::Http::Protocol::ConvertRequest.from_json(JSON.generate(body))

    expect(request).to be_a(Ceradoc::Http::Protocol::ConvertRequest)
    expect(request.input).to eq('= Title')
    expect(request.toc).to be(true)
    expect(request.theme).to eq('modern')
  end
end
