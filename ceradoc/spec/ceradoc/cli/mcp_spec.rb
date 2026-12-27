# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/cli'
require 'json'
require 'stringio'

RSpec.describe Ceradoc::CLI do
  describe '#mcp' do
    # `ceradoc mcp` serves the protocol on the process streams; swap them
    # for in-memory IO so the command runs under RSpec.
    def run_mcp(input)
      original_stdin = $stdin
      original_stdout = $stdout
      $stdin = StringIO.new(input)
      $stdout = StringIO.new

      described_class.new.mcp

      $stdout.string.each_line.map { |line| JSON.parse(line) }
    ensure
      $stdin = original_stdin
      $stdout = original_stdout
    end

    it 'serves the MCP protocol on stdin and stdout' do
      initialize_request = JSON.generate(
        'jsonrpc' => '2.0', 'id' => 1, 'method' => 'initialize',
        'params' => { 'protocolVersion' => '2025-06-18' }
      )
      list_request = JSON.generate('jsonrpc' => '2.0', 'id' => 2, 'method' => 'tools/list')

      responses = run_mcp("#{initialize_request}\n#{list_request}\n")

      expect(responses.length).to eq(2)
      expect(responses[0].dig('result', 'serverInfo')).to eq('name' => 'ceradoc',
                                                             'version' => Ceradoc::VERSION)
      expect(responses[1].dig('result', 'tools').map { |tool| tool['name'] })
        .to include('convert', 'parse', 'lint', 'fmt', 'validate', 'query', 'info', 'formats',
                    'diff', 'fidelity', 'version')
    end
  end
end
