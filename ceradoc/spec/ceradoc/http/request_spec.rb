# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/http'
require 'stringio'

RSpec.describe Ceradoc::Http::Request do
  def read(raw, **options)
    described_class.read(StringIO.new(raw), **options)
  end

  def raw_request(request_line, headers: {}, body: '')
    lines = [request_line]
    lines << 'Host: 127.0.0.1' unless headers.key?('Host')
    headers.each { |name, value| lines << "#{name}: #{value}" }
    lines << "Content-Length: #{body.bytesize}" unless body.empty?
    "#{lines.join("\r\n")}\r\n\r\n#{body}"
  end

  it 'parses a GET request line and headers' do
    request = read(raw_request('GET /formats?verbose=1 HTTP/1.1',
                               headers: { 'X-Test' => 'yes' }))

    expect(request.http_method).to eq('GET')
    expect(request.path).to eq('/formats')
    expect(request.query).to eq('verbose=1')
    expect(request.header('x-test')).to eq('yes')
    expect(request.header('X-TEST')).to eq('yes')
    expect(request.body).to eq('')
  end

  it 'parses a POST request with a body' do
    body = '{"input":"= Title","from":"asciidoc","to":"markdown"}'
    request = read(raw_request('POST /convert HTTP/1.1', body: body))

    expect(request.http_method).to eq('POST')
    expect(request.path).to eq('/convert')
    expect(request.body).to eq(body)
  end

  it 'normalizes the method to uppercase' do
    expect(read(raw_request('get /formats HTTP/1.1')).http_method).to eq('GET')
  end

  it 'coerces direct construction and lowercases header keys' do
    request = described_class.new(http_method: 'post', path: '/convert',
                                  headers: { 'Content-Type' => 'application/json' })

    expect(request.http_method).to eq('POST')
    expect(request.header('content-type')).to eq('application/json')
  end

  it 'rejects a malformed request line' do
    expect { read("NONSENSE\r\n\r\n") }
      .to raise_error(Ceradoc::Http::BadRequest, /malformed request line/)
  end

  it 'rejects an empty request' do
    expect { read('') }
      .to raise_error(Ceradoc::Http::BadRequest, /empty request/)
  end

  it 'rejects a malformed header' do
    expect { read("GET /formats HTTP/1.1\r\nbroken header\r\n\r\n") }
      .to raise_error(Ceradoc::Http::BadRequest, /malformed header/)
  end

  it 'rejects a duplicate Content-Length header' do
    raw = "POST /convert HTTP/1.1\r\nContent-Length: 2\r\nContent-Length: 2\r\n\r\n{}"

    expect { read(raw) }
      .to raise_error(Ceradoc::Http::BadRequest, /duplicate Content-Length/)
  end

  it 'rejects chunked transfer encoding' do
    raw = "POST /convert HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n"

    expect { read(raw) }
      .to raise_error(Ceradoc::Http::BadRequest, /chunked transfer encoding/)
  end

  it 'rejects an invalid Content-Length' do
    raw = "POST /convert HTTP/1.1\r\nContent-Length: ten\r\n\r\n"

    expect { read(raw) }
      .to raise_error(Ceradoc::Http::BadRequest, /invalid Content-Length/)
  end

  it 'rejects a body over the size limit with 413' do
    raw = raw_request('POST /convert HTTP/1.1', body: '0123456789')

    expect { read(raw, max_bytes: 5) }
      .to raise_error(Ceradoc::Http::PayloadTooLarge) do |error|
      expect(error.status).to eq(413)
      expect(error.code).to eq('payload_too_large')
    end
  end

  it 'rejects a truncated body' do
    raw = "POST /convert HTTP/1.1\r\nContent-Length: 10\r\n\r\nshort"

    expect { read(raw) }
      .to raise_error(Ceradoc::Http::BadRequest, /incomplete request body/)
  end

  it 'rejects an oversized header block' do
    raw = raw_request('GET /formats HTTP/1.1', headers: { 'X-Big' => 'x' * 200 })

    expect { read(raw, max_header_bytes: 100) }
      .to raise_error(Ceradoc::Http::BadRequest, /headers too large/)
  end
end
