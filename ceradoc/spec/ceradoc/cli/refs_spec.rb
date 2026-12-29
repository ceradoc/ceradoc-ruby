# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/cli'
require 'fileutils'
require 'tmpdir'
require 'stringio'
require 'json'

RSpec.describe Ceradoc::CLI do
  let(:cli) { described_class.new }
  let(:temp_dir) { Dir.mktmpdir('ceradoc_cli_refs_spec') }

  after do
    FileUtils.remove_entry(temp_dir) if File.directory?(temp_dir)
  end

  def write(name, text)
    path = File.join(temp_dir, name)
    File.write(path, text)
    path
  end

  # Captures stdout and the exit status (nil when the command returned
  # normally) — SystemExit must not escape into RSpec.
  def capture_stdout_with_exit
    original_stdout = $stdout
    $stdout = StringIO.new
    status = nil
    yield
    [$stdout.string, status]
  rescue SystemExit => e
    [$stdout.string, e.status]
  ensure
    $stdout = original_stdout
  end

  describe '#refs' do
    it 'prints the findings grouped by document as text' do
      path = write('doc.adoc', "= Doc\n\nSee <<missing>>.\n")

      output, status = capture_stdout_with_exit do
        cli.options = { format: 'text' }
        cli.refs(path)
      end

      expect(status).to be_nil
      expect(output).to include(File.expand_path(path))
      expect(output).to include('3: [unresolved_xref]')
    end

    it 'prints nothing when the document set is clean' do
      path = write('clean.adoc', "= Clean\n\nBody.\n")

      output, status = capture_stdout_with_exit do
        cli.options = { format: 'text' }
        cli.refs(path)
      end

      expect(status).to be_nil
      expect(output).to eq('')
    end

    it 'emits the typed report as JSON' do
      path = write('doc.adoc', "= Doc\n\nimage::missing.png[Missing]\n")

      output, = capture_stdout_with_exit do
        cli.options = { format: 'json' }
        cli.refs(path)
      end

      data = JSON.parse(output)
      expect(data['findings'].map { |f| f['kind'] }).to eq(['missing_image'])
      expect(data['findings'].first['target']).to eq('missing.png')
      expect(Ceradoc::Refs::Report.from_json(output).size).to eq(1)
    end

    it 'exits 1 with --exit-code when findings exist' do
      path = write('doc.adoc', "= Doc\n\nSee <<missing>>.\n")

      _output, status = capture_stdout_with_exit do
        cli.options = { format: 'text', exit_code: true }
        cli.refs(path)
      end

      expect(status).to eq(1)
    end

    it 'exits zero with --exit-code when the set is clean' do
      path = write('clean.adoc', "= Clean\n\nBody.\n")

      output, status = capture_stdout_with_exit do
        cli.options = { format: 'text', exit_code: true }
        cli.refs(path)
      end

      expect(status).to be_nil
      expect(output).to eq('')
    end

    it 'reports a missing file and exits 1' do
      _output, status = capture_stdout_with_exit do
        cli.options = { format: 'text' }
        cli.refs(File.join(temp_dir, 'missing.adoc'))
      end

      expect(status).to eq(1)
    end

    it 'requires at least one file' do
      _output, status = capture_stdout_with_exit do
        cli.options = { format: 'text' }
        cli.refs
      end

      expect(status).to eq(1)
    end

    it 'rejects an unknown output format' do
      path = write('doc.adoc', "= Doc\n\nBody.\n")

      _output, status = capture_stdout_with_exit do
        cli.options = { format: 'sarif' }
        cli.refs(path)
      end

      expect(status).to eq(1)
    end
  end

  describe 'refs options through Thor' do
    it 'parses the dashed option names' do
      path = write('doc.adoc', "= Doc\n\nSee <<missing>>.\n")

      output, status = capture_stdout_with_exit do
        described_class.start(['refs', '--exit-code', '--format', 'json', path])
      end

      expect(status).to eq(1)
      expect(JSON.parse(output)['findings'].first['target']).to eq('missing')
    end
  end
end
