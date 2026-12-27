# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/cli'
require 'fileutils'
require 'tmpdir'
require 'stringio'

RSpec.describe Ceradoc::CLI do
  let(:cli) { described_class.new }
  let(:temp_dir) { Dir.mktmpdir('ceradoc_cli_fidelity_spec') }
  let(:note_adoc) { "= Doc\n\n[NOTE]\n====\nThis is a note.\n====\n" }

  before { require 'ceradoc/markdown' }

  after do
    FileUtils.remove_entry(temp_dir) if File.directory?(temp_dir)
  end

  def write(name, text)
    path = File.join(temp_dir, name)
    File.write(path, text)
    path
  end

  # Stdout, stderr and the exit status (nil when the command returned
  # normally) — the report prints on stderr, and SystemExit must not
  # escape into RSpec.
  def run_convert(file, **options)
    capture_streams do
      cli.options = { verbose: false }.merge(options)
      cli.convert(file)
    end
  end

  # Run the CLI through Thor, capturing stdout, stderr and the exit status.
  def run_thor(*args)
    capture_streams { described_class.start(args) }
  end

  def capture_streams
    original_stdout = $stdout
    original_stderr = $stderr
    $stdout = StringIO.new
    $stderr = StringIO.new
    status = nil
    begin
      yield
    rescue SystemExit => e
      status = e.status
    ensure
      stdout = $stdout.string
      stderr = $stderr.string
      $stdout = original_stdout
      $stderr = original_stderr
    end
    [stdout, stderr, status]
  end

  describe '#convert --report' do
    it 'prints the converted output on stdout and the report on stderr' do
      path = write('note.adoc', note_adoc)

      stdout, stderr, status = run_convert(path, to: 'markdown', report: true, report_format: 'text')

      expect(status).to be_nil
      expect(stdout).to include('**NOTE:**')
      expect(stderr).to include('fidelity: asciidoc -> markdown: not lossless')
      expect(stderr).to include('- annotation_block[1] (AnnotationBlock) line 3:')
    end

    it 'prints the report on stderr when the output goes to a file' do
      path = write('note.adoc', note_adoc)
      output = File.join(temp_dir, 'note.md')

      stdout, stderr, status = run_convert(path, to: 'markdown', output: output,
                                                 report: true, report_format: 'text')

      expect(status).to be_nil
      expect(stdout).to eq('')
      expect(File.read(output)).to include('**NOTE:**')
      expect(stderr).to include('fidelity: asciidoc -> markdown: not lossless')
    end

    it 'emits the typed report as JSON' do
      path = write('note.adoc', note_adoc)

      _stdout, stderr, status = run_convert(path, to: 'markdown', report: true,
                                                  report_format: 'json')

      expect(status).to be_nil
      report = Ceradoc::Fidelity::Report.from_json(stderr)
      expect(report.target_format).to eq('markdown')
      expect(report.lossy?).to be(true)
      expect(report.summary.dropped).to be >= 1
    end

    it 'prints a lossless report for a lossless conversion' do
      path = write('doc.adoc', "= Doc\n\nBody.\n")

      _stdout, stderr, status = run_convert(path, to: 'asciidoc', report: true, report_format: 'text')

      expect(status).to be_nil
      expect(stderr).to include('fidelity: asciidoc -> asciidoc: lossless')
    end

    it 'exits 1 with --require-lossless when the conversion is lossy' do
      path = write('note.adoc', note_adoc)

      _stdout, stderr, status = run_convert(path, to: 'markdown', require_lossless: true)

      expect(status).to eq(1)
      expect(stderr).to include('annotation_block[1] (AnnotationBlock)')
      expect(stderr).to include('not verified lossless')
    end

    it 'exits zero with --require-lossless when the conversion is lossless' do
      path = write('doc.adoc', "= Doc\n\nBody.\n")

      _stdout, _stderr, status = run_convert(path, to: 'asciidoc', require_lossless: true)

      expect(status).to be_nil
    end

    it 'exits 1 with --require-lossless when losslessness is unknown' do
      path = write('doc.adoc', "= Doc\n\nBody.\n")

      _stdout, stderr, status = run_convert(path, to: 'mirror_json', require_lossless: true)

      expect(status).to eq(1)
      expect(stderr).to include('unknown')
      expect(stderr).to include('cannot be re-parsed')
    end

    it 'rejects an unknown --report-format' do
      path = write('doc.adoc', "= Doc\n\nBody.\n")

      _stdout, stderr, status = run_convert(path, to: 'markdown', report: true, report_format: 'xml')

      expect(status).to eq(1)
      expect(stderr).to include('--report-format')
    end

    it 'rejects --report and --require-lossless with --batch' do
      path = write('doc.adoc', "= Doc\n\nBody.\n")

      _stdout, stderr, status = run_convert(path, batch: File.join(temp_dir, '*.adoc'),
                                                  to: 'markdown', report: true)

      expect(status).to eq(1)
      expect(stderr).to include('--batch')
    end
  end

  describe 'fidelity options through Thor' do
    it 'parses the dashed option names' do
      path = write('note.adoc', note_adoc)

      _stdout, stderr, status = run_thor('convert', path, '--to', 'markdown', '--report',
                                         '--report-format', 'json', '--require-lossless')

      expect(status).to eq(1)
      expect(stderr).to include('"target_format": "markdown"')
      expect(stderr).to include('"lossless": false')
      expect(stderr).to include('not verified lossless')
    end
  end
end
