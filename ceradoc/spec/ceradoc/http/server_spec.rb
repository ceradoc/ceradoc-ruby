# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/http'
require 'json'
require 'socket'

RSpec.describe Ceradoc::Http::Server do
  # One raw HTTP/1.1 round trip over a real TCPSocket against the bound
  # server: the request bytes go out as written, the response bytes come
  # back as written.
  def exchange(port, raw)
    socket = TCPSocket.new('127.0.0.1', port)
    socket.write(raw)
    response = socket.read
    socket.close
    response
  end

  def request_bytes(http_method, path, body: nil, headers: {})
    lines = ["#{http_method} #{path} HTTP/1.1", 'Host: 127.0.0.1']
    headers.each { |name, value| lines << "#{name}: #{value}" }
    if body
      lines << 'Content-Type: application/json'
      lines << "Content-Length: #{body.bytesize}"
    end
    "#{lines.join("\r\n")}\r\n\r\n#{body}"
  end

  # "HTTP/1.1 200 OK\r\n...\r\n\r\n{...}" -> [status, headers, parsed body]
  def parse(response)
    head, body = response.split("\r\n\r\n", 2)
    status_line, *header_lines = head.split("\r\n")
    headers = header_lines.to_h { |line| line.split(': ', 2) }
    [status_line.split[1].to_i, headers, body]
  end

  def with_server(**options)
    server = described_class.new(port: 0, **options)
    server.bind
    thread = Thread.new { server.run }
    yield server
  ensure
    server&.stop
    thread&.join(5)
  end

  it 'binds 127.0.0.1:9292 by default' do
    server = described_class.new

    expect(server.host).to eq('127.0.0.1')
    expect(server.port).to eq(9292)
  end

  it 'serves GET /formats over HTTP/1.1 with JSON content type and length' do
    with_server do |server|
      status, headers, body = parse(exchange(server.port, request_bytes('GET', '/formats')))

      expect(status).to eq(200)
      expect(headers['Content-Type']).to eq('application/json')
      expect(headers['Content-Length']).to eq(body.bytesize.to_s)
      expect(headers['Connection']).to eq('close')
      expect(JSON.parse(body)['formats'].map { |format| format['name'] })
        .to include('asciidoc', 'markdown')
    end
  end

  it 'serves a POST conversion over a socket' do
    body = JSON.generate(input: "= Title\n\nHello *world*.\n",
                         from: 'asciidoc', to: 'markdown')
    with_server do |server|
      response = exchange(server.port,
                          request_bytes('POST', '/convert', body: body))

      status, _headers, response_body = parse(response)
      expect(status).to eq(200)
      expect(JSON.parse(response_body)['output']).to include('Hello **world**.')
    end
  end

  it 'answers malformed JSON with the 400 error envelope' do
    with_server do |server|
      response = exchange(server.port, request_bytes('POST', '/convert', body: 'not json'))
      status, _headers, body = parse(response)

      expect(status).to eq(400)
      expect(JSON.parse(body)).to include(
        'error' => hash_including('code' => 'invalid_request')
      )
    end
  end

  it 'answers an unknown path with 404' do
    with_server do |server|
      status, _headers, body = parse(exchange(server.port, request_bytes('GET', '/nonesuch')))

      expect(status).to eq(404)
      expect(JSON.parse(body).dig('error', 'code')).to eq('not_found')
    end
  end

  it 'answers a malformed HTTP request with 400' do
    with_server do |server|
      status, _headers, body = parse(exchange(server.port, "NONSENSE\r\n\r\n"))

      expect(status).to eq(400)
      expect(JSON.parse(body).dig('error', 'code')).to eq('invalid_request')
    end
  end

  it 'enforces the request size limit with 413' do
    with_server(max_request_bytes: 16) do |server|
      response = exchange(server.port,
                          request_bytes('POST', '/convert',
                                        body: JSON.generate(input: 'x' * 100)))
      status, _headers, body = parse(response)

      expect(status).to eq(413)
      expect(JSON.parse(body).dig('error', 'code')).to eq('payload_too_large')
    end
  end

  it 'requires the bearer token when configured' do
    with_server(token: 's3cret') do |server|
      status, _headers, body = parse(exchange(server.port, request_bytes('GET', '/formats')))
      expect(status).to eq(401)
      expect(JSON.parse(body).dig('error', 'code')).to eq('unauthorized')

      allowed = exchange(server.port,
                         request_bytes('GET', '/formats',
                                       headers: { 'Authorization' => 'Bearer s3cret' }))
      expect(parse(allowed).first).to eq(200)
    end
  end

  it 'serves requests sequentially and stops cleanly' do
    with_server do |server|
      first = parse(exchange(server.port, request_bytes('GET', '/version')))
      second = parse(exchange(server.port, request_bytes('GET', '/version')))

      expect(first.first).to eq(200)
      expect(second.first).to eq(200)
    end
  end
end
