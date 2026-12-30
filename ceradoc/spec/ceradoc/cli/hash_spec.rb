# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/cli'
require 'fileutils'
require 'tmpdir'
require 'stringio'
require 'ceradoc/rst'

RSpec.describe Ceradoc::Fingerprint::Command do
  let(:temp_dir) { Dir.mktmpdir('ceradoc_cli_hash_spec') }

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
  # normally) — SystemExit must not escape into RSpec.
  def run_hash(*argv)
    original_stdout = $stdout
    original_stderr = $stderr
    $stdout = StringIO.new
    $stderr = StringIO.new
    described_class.start(argv.flatten)
    [$stdout.string, $stderr.string, nil]
  rescue SystemExit => e
    [$stdout.string, $stderr.string, e.status]
  ensure
    $stdout = original_stdout
    $stderr = original_stderr
  end

  it 'is a registered CLI command' do
    expect(Ceradoc::CLI.commands).to include('hash')
    expect(Ceradoc::CLI.commands['hash'].description).to include('Semantic document fingerprint')
  end

  it 'dispatches through the CLI as the hash subcommand' do
    path = write('doc.adoc', "= Doc\n\nBody.\n")

    output, _stderr, status = capture_cli_hash(path)

    expect(status).to be_nil
    expect(output).to eq("#{Ceradoc.fingerprint(path)}  #{path}\n")
  end

  def capture_cli_hash(*argv)
    original_stdout = $stdout
    original_stderr = $stderr
    $stdout = StringIO.new
    $stderr = StringIO.new
    Ceradoc::CLI.start(['hash', *argv])
    [$stdout.string, $stderr.string, nil]
  rescue SystemExit => e
    [$stdout.string, $stderr.string, e.status]
  ensure
    $stdout = original_stdout
    $stderr = original_stderr
  end

  it 'prints the fingerprint and path for a file' do
    path = write('doc.adoc', "= Doc\n\nBody.\n")

    output, stderr, status = run_hash(path)

    expect(status).to be_nil
    expect(stderr).to eq('')
    expect(output).to eq("#{Ceradoc.fingerprint(path)}  #{path}\n")
  end

  it 'prints one line per file in argument order' do
    adoc_path = write('a.adoc', "= Doc\n\nBody.\n")
    md_path = write('b.md', "# Doc\n\nOther.\n")

    output, _stderr, status = run_hash(adoc_path, md_path)

    expect(status).to be_nil
    expect(output).to eq(
      "#{Ceradoc.fingerprint(adoc_path)}  #{adoc_path}\n" \
      "#{Ceradoc.fingerprint(md_path)}  #{md_path}\n"
    )
  end

  it 'prints the same fingerprint for a reflowed file' do
    original = write('original.adoc', "= Title\n\npara\n\n== Section\n\nbody\n")
    reflowed = write('reflowed.adoc', "= Title\n\n\n\n\npara\n\n== Section\n\nbody\n")

    original_output, = run_hash(original)
    reflowed_output, = run_hash(reflowed)

    expect(original_output.split.first).to eq(reflowed_output.split.first)
  end

  it 'prints the same fingerprint for a lossless converted document' do
    md_path = write('doc.md', "Intro paragraph.\n\n- one\n- two\n")
    rst_text = Ceradoc.convert(File.read(md_path), from: :markdown, to: :rst)
    rst_path = write('doc.rst', rst_text)

    md_output, = run_hash(md_path)
    rst_output, = run_hash(rst_path)

    expect(md_output.split.first).to eq(rst_output.split.first)
  end

  it 'emits the typed report as JSON' do
    path = write('doc.adoc', "= Doc\n\nBody.\n")

    output, _stderr, status = run_hash(path, '--format', 'json')

    expect(status).to be_nil
    expect(JSON.parse(output)).to eq(
      'files' => [
        { 'path' => path, 'fingerprint' => Ceradoc.fingerprint(path), 'format' => 'asciidoc' }
      ]
    )
    expect(Ceradoc::Fingerprint::Report.from_json(output).files.first.fingerprint)
      .to eq(Ceradoc.fingerprint(path))
  end

  it 'takes --from for a file with no detectable extension' do
    path = write('doc.txt', "= Doc\n\nBody.\n")

    output, _stderr, status = run_hash(path, '--from', 'adoc')

    expect(status).to be_nil
    expect(output).to eq("#{Ceradoc.fingerprint(path, from: :asciidoc)}  #{path}\n")
  end

  it 'emits the normalized format in JSON when --from is given' do
    path = write('doc.txt', "= Doc\n\nBody.\n")

    output, = run_hash(path, '--from', 'adoc', '--format', 'json')

    expect(JSON.parse(output)['files'].first['format']).to eq('asciidoc')
  end

  it 'reports a missing file and exits 1' do
    _output, stderr, status = run_hash(File.join(temp_dir, 'missing.adoc'))

    expect(status).to eq(1)
    expect(stderr).to include('not found')
  end

  it 'exits 1 when no file is given' do
    _output, stderr, status = run_hash

    expect(status).to eq(1)
    expect(stderr).to include('at least one FILE')
  end

  it 'rejects an unknown output format' do
    path = write('doc.adoc', "= Doc\n\nBody.\n")

    _output, stderr, status = run_hash(path, '--format', 'sarif')

    expect(status).to eq(1)
    expect(stderr).to include('unknown --format')
  end

  it 'shows the hash banner in help' do
    help, _stderr, _status = run_hash('--help')

    expect(help).to include('ceradoc hash FILE...')
  end
end
