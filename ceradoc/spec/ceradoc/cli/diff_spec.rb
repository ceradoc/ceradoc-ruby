# frozen_string_literal: true

require 'spec_helper'
require 'ceradoc/cli'
require 'fileutils'
require 'tmpdir'
require 'stringio'

RSpec.describe Ceradoc::CLI do
  let(:cli) { described_class.new }
  let(:temp_dir) { Dir.mktmpdir('ceradoc_cli_diff_spec') }

  before { require 'ceradoc/markdown' }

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

  describe '#diff' do
    it 'prints one line per change as text' do
      old_path = write('old.adoc', "= Doc\n\n== Old Title\n\nBody.\n")
      new_path = write('new.adoc', "= Doc\n\n== New Title\n\nBody.\n")

      output, status = capture_stdout_with_exit do
        cli.options = { format: 'text' }
        cli.diff(old_path, new_path)
      end

      expect(status).to be_nil
      expect(output).to eq("~ section[1]: \"Old Title\" → \"New Title\"\n")
    end

    it 'prints nothing when the documents are semantically equal' do
      old_path = write('old.adoc', "= Doc\n\nBody.\n")
      new_path = write('new.adoc', "= Doc\n\n\n\nBody.\n")

      output, status = capture_stdout_with_exit do
        cli.options = { format: 'text' }
        cli.diff(old_path, new_path)
      end

      expect(status).to be_nil
      expect(output).to eq('')
    end

    it 'emits the typed report as JSON' do
      old_path = write('old.adoc', "= Doc\n\none\n")
      new_path = write('new.adoc', "= Doc\n\ntwo\n")

      output, = capture_stdout_with_exit do
        cli.options = { format: 'json' }
        cli.diff(old_path, new_path)
      end

      expect(JSON.parse(output)['changes'].map { |c| c['path'] }).to eq(['paragraph[1]'])
      expect(Ceradoc::Diff::Report.from_json(output).changed?).to be(true)
    end

    it 'exits 1 with --exit-code when the documents differ' do
      old_path = write('old.adoc', "= Doc\n\none\n")
      new_path = write('new.adoc', "= Doc\n\ntwo\n")

      _output, status = capture_stdout_with_exit do
        cli.options = { format: 'text', exit_code: true }
        cli.diff(old_path, new_path)
      end

      expect(status).to eq(1)
    end

    it 'exits zero with --exit-code when the documents are equal' do
      old_path = write('old.adoc', "= Doc\n\nBody.\n")
      new_path = write('new.adoc', "= Doc\n\n\n\nBody.\n")

      output, status = capture_stdout_with_exit do
        cli.options = { format: 'text', exit_code: true }
        cli.diff(old_path, new_path)
      end

      expect(status).to be_nil
      expect(output).to eq('')
    end

    it 'takes --from-a and --from-b for files with no detectable format' do
      old_path = write('old', "= Doc\n\none\n")
      new_path = write('new', "= Doc\n\ntwo\n")

      output, status = capture_stdout_with_exit do
        cli.options = { format: 'text', from_a: 'adoc', from_b: 'adoc' }
        cli.diff(old_path, new_path)
      end

      expect(status).to be_nil
      expect(output).to include('~ paragraph[1]')
    end

    it 'compares documents in different formats' do
      adoc_path = write('doc.adoc', "= Doc\n\n== Section\n\nBody.\n")
      md_path = write('doc.md', "# Doc\n\n## Section\n\nBody.\n")

      output, status = capture_stdout_with_exit do
        cli.options = { format: 'text' }
        cli.diff(adoc_path, md_path)
      end

      expect(status).to be_nil
      # The Markdown lane has no document header — the conversion downgrades
      # it to a section — and the diff reports that instead of hiding it.
      expect(output).to include('header[1] (HeaderElement)')
    end

    it 'reports a missing file and exits 1' do
      new_path = write('new.adoc', "= Doc\n\nBody.\n")

      _output, status = capture_stdout_with_exit do
        cli.options = { format: 'text' }
        cli.diff(File.join(temp_dir, 'missing.adoc'), new_path)
      end

      expect(status).to eq(1)
    end

    it 'rejects an unknown output format' do
      old_path = write('old.adoc', "= Doc\n\none\n")
      new_path = write('new.adoc', "= Doc\n\ntwo\n")

      _output, status = capture_stdout_with_exit do
        cli.options = { format: 'sarif' }
        cli.diff(old_path, new_path)
      end

      expect(status).to eq(1)
    end
  end

  describe 'diff options through Thor' do
    it 'parses the dashed option names' do
      old_path = write('old.adoc', "= Doc\n\none\n")
      new_path = write('new.adoc', "= Doc\n\ntwo\n")

      output, status = capture_stdout_with_exit do
        described_class.start(['diff', '--exit-code', '--from-a', 'asciidoc',
                               '--from-b', 'asciidoc', old_path, new_path])
      end

      expect(status).to eq(1)
      expect(output).to include('~ paragraph[1]')
    end
  end
end
