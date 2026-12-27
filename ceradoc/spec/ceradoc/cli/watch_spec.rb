# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/cli'
require 'fileutils'
require 'tmpdir'
require 'stringio'
require 'open3'
require 'timeout'

RSpec.describe Ceradoc::Watch::Command do
  let(:temp_dir) { Dir.mktmpdir('ceradoc_cli_watch_spec') }
  let(:glob) { File.join(temp_dir, '*.adoc') }

  after { FileUtils.remove_entry(temp_dir) if File.directory?(temp_dir) }

  def write(name, text)
    path = File.join(temp_dir, name)
    File.write(path, text)
    path
  end

  # Stdout, stderr and the exit status (nil when the command returned
  # normally) — SystemExit must not escape into RSpec.
  def run_watch(*argv)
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
    expect(Ceradoc::CLI.commands).to include('watch')
    expect(Ceradoc::CLI.commands['watch'].description).to include('Rebuild changed documents')
  end

  it 'runs one pass with --once, writes the outputs and exits 0' do
    write('a.adoc', "Shared notice text.\n")
    write('b.adoc', "= Book\n\ninclude::a.adoc[]\n\nAfter.\n")
    out = File.join(temp_dir, 'out')

    stdout, _stderr, status = run_watch(glob, '--to', 'html', '--output-dir', out, '--once')

    expect(status).to be_nil
    expect(stdout.lines.grep(/^rebuilt /).length).to eq(2)
    expect(stdout).to include('2 rebuilt')
    expect(Dir.children(out).sort).to eq(%w[a.html b.html])
    expect(File.read(File.join(out, 'b.html'))).to include('Shared notice text.')
  end

  it 'requires --to and at least one GLOB' do
    _stdout, stderr, status = run_watch(glob, '--once')
    expect(status).to eq(1)
    expect(stderr).to include('--to is required')

    _stdout, stderr, status = run_watch('--to', 'html', '--once')
    expect(status).to eq(1)
    expect(stderr).to include('at least one GLOB')
  end

  it 'rejects an unknown --fail-on and a glob that matches nothing' do
    write('a.adoc', "= A\n\nBody.\n")

    _stdout, stderr, status = run_watch(glob, '--to', 'html', '--once', '--fail-on', 'catastrophic')
    expect(status).to eq(1)
    expect(stderr).to include('fail_on')

    _stdout, stderr, status = run_watch(File.join(temp_dir, 'missing', '*.adoc'),
                                        '--to', 'html', '--once')
    expect(status).to eq(1)
    expect(stderr).to include('no documents match')
  end

  it 'exits non-zero with --once when a conversion fails' do
    write('broken.adoc', "= Broken\n\ninclude::missing.adoc[]\n")

    stdout, stderr, status = run_watch(glob, '--to', 'html', '--once')

    expect(status).to eq(1)
    expect(stdout).to include('0 rebuilt')
    expect(stderr).to include('failed:').and include('missing.adoc')
  end

  it 'prints lint diagnostics and honours --fail-on with --once' do
    write('untitled.adoc', "Just a paragraph.\n")

    stdout, _stderr, status = run_watch(glob, '--to', 'markdown', '--once',
                                        '--lint', '--fail-on', 'error')
    expect(status).to be_nil
    expect(stdout).to include('[ADOC002]')

    _stdout, _stderr, status = run_watch(glob, '--to', 'markdown', '--once',
                                         '--lint', '--fail-on', 'warning')
    expect(status).to eq(1)
  end

  it 'names a non-canonical file under --fmt-check without rewriting it' do
    messy = write('messy.adoc', "= Title\n\n\n\n\nBody.\n")
    before = File.read(messy)

    _stdout, stderr, status = run_watch(glob, '--to', 'markdown', '--once', '--fmt-check')

    expect(status).to eq(1)
    expect(stderr).to include('not canonically formatted')
    expect(File.read(messy)).to eq(before)
  end

  it 'documents every option in --help' do
    help, _stderr, _status = run_watch('--help')

    expect(help).to include('ceradoc watch GLOB...')
    %w[--to --from --output-dir --lint --fmt-check --interval --debounce
       --once --fail-on --resolve-includes --missing-include].each do |flag|
      expect(help).to include(flag)
    end
  end

  it 'exits 0 on SIGINT after a pass' do
    skip 'POSIX signal semantics: INT is not portable to Windows' if RUBY_PLATFORM.match?(/mingw|mswin|windows/)

    write('a.adoc', "= A\n\nBody.\n")
    out = File.join(temp_dir, 'out')
    exe = File.expand_path('../../../exe/ceradoc', __dir__)

    status = nil
    stdout = nil
    Timeout.timeout(600) do
      Open3.popen3(Gem.ruby, exe, 'watch', glob, '--to', 'markdown',
                   '--output-dir', out, '--interval', '0.2') do |stdin, stdout_io, _stderr, waiter|
        stdin.close
        # Wait for the cold pass to land its output, then interrupt the
        # loop between passes.
        sleep 0.1 until File.exist?(File.join(out, 'a.md'))
        Process.kill('INT', waiter.pid)
        status = waiter.value
        stdout = stdout_io.read
      ensure
        Process.kill('KILL', waiter.pid) unless status
      end
    end

    expect(status.exitstatus).to eq(0)
    expect(stdout).to include('rebuilt')
  end
end
