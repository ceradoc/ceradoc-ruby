# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/cli'
require 'fileutils'
require 'tmpdir'
require 'stringio'

# `ceradoc convert --cache DIR` (#763): single-file and --batch
# conversions consult and populate Ceradoc::Cache; output is
# byte-identical with and without the cache; --stats reports
# hits/misses/size on stderr; --no-cache disables the cache.
RSpec.describe 'ceradoc convert --cache' do
  let(:dir) { Dir.mktmpdir('ceradoc_cli_cache_spec') }
  let(:cache_dir) { File.join(dir, 'cache') }
  let(:input) { File.join(dir, 'input.md') }

  before do
    File.write(input, "# Title\n\nParagraph content.\n")
  end

  after { FileUtils.remove_entry(dir) if File.directory?(dir) }

  # Stdout, stderr and the exit status (nil when the command returned
  # normally) — SystemExit must not escape into RSpec.
  def run_convert(*argv)
    original_stdout = $stdout
    original_stderr = $stderr
    $stdout = StringIO.new
    $stderr = StringIO.new
    Ceradoc::CLI.start(argv.flatten)
    [$stdout.string, $stderr.string, nil]
  rescue SystemExit => e
    [$stdout.string, $stderr.string, e.status]
  ensure
    $stdout = original_stdout
    $stderr = original_stderr
  end

  it 'populates the cache on the first conversion and hits it on the second' do
    first_out, first_err, first_status =
      run_convert('convert', input, '--to', 'asciidoc', '--cache', cache_dir, '--stats')
    expect(first_status).to be_nil
    expect(first_err).to include('cache: hits=0 misses=1 size=1')

    second_out, second_err, second_status =
      run_convert('convert', input, '--to', 'asciidoc', '--cache', cache_dir, '--stats')
    expect(second_status).to be_nil
    expect(second_out).to eq(first_out)
    expect(second_err).to include('cache: hits=1 misses=0 size=1')
    expect(Dir.glob(File.join(cache_dir, '*', '*.json')).size).to eq(1)
  end

  it 'produces byte-identical output with and without the cache' do
    plain, = run_convert('convert', input, '--to', 'asciidoc')
    fresh, = run_convert('convert', input, '--to', 'asciidoc', '--cache', cache_dir)
    cached, = run_convert('convert', input, '--to', 'asciidoc', '--cache', cache_dir)

    expect(fresh).to eq(plain)
    expect(cached.b).to eq(plain.b)
    expect(plain).to include('Paragraph content.')
  end

  it 'writes the cache entry unchanged into the output file' do
    output = File.join(dir, 'out.adoc')
    run_convert('convert', input, '--to', 'asciidoc', '-o', output, '--cache', cache_dir)
    written = File.read(output)
    run_convert('convert', input, '--to', 'asciidoc', '-o', output, '--cache', cache_dir)

    expect(File.read(output).b).to eq(written.b)
  end

  it 'disables the cache with --no-cache' do
    out, _err, status =
      run_convert('convert', input, '--to', 'asciidoc', '--cache', cache_dir, '--no-cache')

    expect(status).to be_nil
    expect(out).to include('Paragraph content.')
    expect(Dir.exist?(cache_dir)).to be(false)
  end

  it 'keys a different conversion option to a separate entry' do
    run_convert('convert', input, '--to', 'asciidoc', '--cache', cache_dir)
    _out, err, status =
      run_convert('convert', input, '--to', 'asciidoc', '--cache', cache_dir,
                  '--stats', '--lang', 'fr')

    expect(status).to be_nil
    expect(err).to include('cache: hits=0 misses=1 size=2')
  end

  it 'misses when the input bytes change' do
    run_convert('convert', input, '--to', 'asciidoc', '--cache', cache_dir)
    File.write(input, "# Title\n\nEdited content.\n")
    out, err, status =
      run_convert('convert', input, '--to', 'asciidoc', '--cache', cache_dir, '--stats')

    expect(status).to be_nil
    expect(err).to include('cache: hits=0 misses=1 size=2')
    expect(out).to include('Edited content.')
  end

  it 'requires --cache for --stats' do
    _out, err, status = run_convert('convert', input, '--to', 'asciidoc', '--stats')

    expect(status).to eq(1)
    expect(err).to include('--stats requires --cache')
  end

  it 'records the key, formats and output in the entry' do
    run_convert('convert', input, '--to', 'asciidoc', '--cache', cache_dir)
    path = Dir.glob(File.join(cache_dir, '*', '*.json')).first
    entry = Ceradoc::Cache::Entry.from_json(File.read(path))

    expect(entry.key).to match(/\A[0-9a-f]{64}\z/)
    expect(entry.source_format).to eq('markdown')
    expect(entry.target_format).to eq('asciidoc')
    expect(entry.created).to match(/\A\d{4}-\d{2}-\d{2}T/)
    expect(entry.content).to include('Paragraph content.')
  end

  describe 'with --batch' do
    let(:batch_dir) { File.join(dir, 'batch') }
    let(:out_dir) { File.join(dir, 'out') }
    let(:glob) { File.join(batch_dir, '*.md') }

    before do
      FileUtils.mkdir_p(batch_dir)
      File.write(File.join(batch_dir, 'a.md'), "# Alpha\n\nOne.\n")
      File.write(File.join(batch_dir, 'b.md'), "# Beta\n\nTwo.\n")
    end

    it 'consults the cache per document and populates it on a miss' do
      first_out, first_err, first_status =
        run_convert('convert', '--batch', glob, '--to', 'html', '--output-dir', out_dir,
                    '--cache', cache_dir, '--stats')
      expect(first_status).to be_nil
      expect(first_out).to include('Converted 2 of 2 documents')
      expect(first_err).to include('cache: hits=0 misses=2 size=2')
      entries = Dir.glob(File.join(cache_dir, '*', '*.json'))
                   .map { |path| Ceradoc::Cache::Entry.from_json(File.read(path)) }
      expect(entries.map(&:source_format).uniq).to eq(['markdown'])
      expect(entries.map(&:target_format).uniq).to eq(['html'])
      first_a = File.read(File.join(out_dir, 'a.html'))

      second_out, second_err, second_status =
        run_convert('convert', '--batch', glob, '--to', 'html', '--output-dir', out_dir,
                    '--cache', cache_dir, '--stats')
      expect(second_status).to be_nil
      expect(second_out).to include('Converted 2 of 2 documents')
      expect(second_err).to include('cache: hits=2 misses=0 size=2')
      expect(File.read(File.join(out_dir, 'a.html'))).to eq(first_a)
    end

    it 'misses a changed document and reuses the unchanged one' do
      run_convert('convert', '--batch', glob, '--to', 'html', '--cache', cache_dir)
      File.write(File.join(batch_dir, 'a.md'), "# Alpha\n\nEdited.\n")
      out, err, status =
        run_convert('convert', '--batch', glob, '--to', 'html', '--cache', cache_dir, '--stats')

      expect(status).to be_nil
      expect(out).to include('Converted 2 of 2 documents')
      expect(err).to include('cache: hits=1 misses=1 size=3')
    end
  end
end
