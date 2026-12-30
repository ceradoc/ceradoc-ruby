# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/cli'
require 'json'
require 'open3'
require 'socket'
require 'timeout'

RSpec.describe Ceradoc::Http::Command do
  it 'is a registered CLI command' do
    expect(Ceradoc::CLI.commands).to include('serve')
    expect(Ceradoc::CLI.commands['serve'].description).to include('HTTP conversion API')
  end

  it 'documents every option in --help' do
    expect { described_class.start(['--help']) }.to output(
      a_string_including('ceradoc serve [OPTIONS]', '--host', '--port', '--token')
    ).to_stdout
  end

  # A raw HTTP/1.1 GET over a socket, returning the parsed status and body.
  def get(port, path, headers: {})
    socket = TCPSocket.new('127.0.0.1', port)
    lines = ["GET #{path} HTTP/1.1", 'Host: 127.0.0.1']
    headers.each { |name, value| lines << "#{name}: #{value}" }
    socket.write("#{lines.join("\r\n")}\r\n\r\n")
    response = socket.read
    socket.close
    head, body = response.split("\r\n\r\n", 2)
    [head.split[1].to_i, body]
  end

  it 'serves the HTTP API through `ceradoc serve` and exits 0 on SIGINT' do
    skip 'POSIX signal semantics: INT is not portable to Windows' if RUBY_PLATFORM.match?(/mingw|mswin|windows/)

    exe = File.expand_path('../../../exe/ceradoc', __dir__)
    status = nil
    port = nil

    Timeout.timeout(180) do
      Open3.popen3(Gem.ruby, exe, 'serve', '--port', '0', '--token', 's3cret') do |stdin, stdout_io, _stderr, waiter|
        stdin.close
        ready = stdout_io.gets
        port = ready[/:(\d+)\b/, 1].to_i
        expect(ready).to include('Ceradoc HTTP API listening on http://127.0.0.1:')

        unauthorized, = get(port, '/formats')
        authorized, body = get(port, '/formats', headers: { 'Authorization' => 'Bearer s3cret' })

        expect(unauthorized).to eq(401)
        expect(authorized).to eq(200)
        expect(JSON.parse(body)['formats'].map { |format| format['name'] })
          .to include('asciidoc', 'markdown')

        Process.kill('INT', waiter.pid)
        stdout_io.read
        status = waiter.value
      ensure
        Process.kill('KILL', waiter.pid) unless status
      end
    end

    expect(port).to be_a(Integer)
    expect(port).to be_positive
    expect(status.exitstatus).to eq(0)
  end
end
