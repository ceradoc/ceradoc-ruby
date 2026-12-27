# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'fileutils'

RSpec.describe Ceradoc::Watch do
  let(:dir) { Dir.mktmpdir('ceradoc_watch_spec') }

  after { FileUtils.remove_entry(dir) if File.directory?(dir) }

  def write(name, text)
    path = File.join(dir, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
    path
  end

  # B includes A; C is unrelated.
  def write_corpus
    a = write('a.adoc', "Shared notice text.\n")
    b = write('b.adoc', "= Book\n\ninclude::a.adoc[]\n\nAfter.\n")
    c = write('c.adoc', "= Standalone\n\nUnrelated.\n")
    [a, b, c]
  end

  def glob = File.join(dir, '**', '*.adoc')

  def out_dir = File.join(dir, 'build')

  # A fake clock and scripted edits: a block queued in +ticks+ runs when
  # the poller waits its interval, a block queued in +bursts+ runs during
  # the debounce window — so a spec drives whole passes without sleeping.
  # Returns the sleeper, the clock, both queues and the sleep log.
  def scripted(interval: 1.0)
    now = [0.0]
    sleeps = []
    ticks = []
    bursts = []
    sleeper = lambda do |seconds|
      sleeps << seconds
      now[0] += seconds
      queue = seconds == interval ? ticks : bursts
      queue.shift&.call
    end
    [sleeper, -> { now[0] }, ticks, bursts, sleeps]
  end

  describe 'incremental passes over the include graph' do
    it 'rebuilds a saved file and its includer, and only those' do
      a, b, _c = write_corpus
      c = File.join(dir, 'c.adoc')
      sleeper, clock, ticks, _bursts, _sleeps = scripted
      session = described_class::Session.new(
        glob, to: :html, output_dir: out_dir, interval: 1.0, debounce: 0.1,
              sleeper: sleeper, clock: clock
      )
      ticks << -> { File.write(a, "Shared notice text, edited.\n") }
      ticks << -> { File.write(c, "= Standalone\n\nUnrelated, edited.\n") }

      results = session.run(stop: -> { ticks.empty? })

      expect(results.length).to eq(3)
      cold, edited_included, edited_unrelated = results
      expect(cold.reparse).to eq([a, b, c].sort)
      expect(cold.rebuilt).to eq([a, b, c].sort)

      expect(edited_included.changed).to eq([a])
      expect(edited_included.reparse).to eq([a, b].sort)
      expect(edited_included.rebuilt).to eq([a, b].sort)
      expect(edited_included.reused).to eq([c])
      expect(edited_included.failures).to be_empty
      expect(File.read(File.join(out_dir, 'b.html')))
        .to include('Shared notice text, edited.')

      expect(edited_unrelated.changed).to eq([c])
      expect(edited_unrelated.reparse).to eq([c])
      expect(edited_unrelated.rebuilt).to eq([c])
      expect(edited_unrelated.reused).to eq([a, b].sort)
    end

    it 'debounces a burst of saves into one pass' do
      a, b, _c = write_corpus
      sleeper, clock, ticks, bursts, sleeps = scripted
      session = described_class::Session.new(
        glob, to: :html, output_dir: out_dir, interval: 1.0, debounce: 0.1,
              sleeper: sleeper, clock: clock
      )
      ticks << -> { File.write(a, "Burst edit of the notice.\n") }
      bursts << -> { File.write(b, "= Book\n\ninclude::a.adoc[]\n\nBurst afterword.\n") }

      results = session.run(stop: -> { ticks.empty? && bursts.empty? })

      expect(results.length).to eq(2)
      expect(results.last.changed).to eq([a, b].sort)
      expect(results.last.reparse).to eq([a, b].sort)
      # one interval wait, then two debounce waits: the burst's second
      # save extended the window, the next quiet wait closed it
      expect(sleeps.length).to eq(3)
      expect(sleeps).to include(a_value_within(1e-9).of(0.1))
    end

    it 'stops after the requested number of incremental passes' do
      a = write('a.adoc', "Only document.\n")
      sleeper, clock, ticks, _bursts, _sleeps = scripted
      session = described_class::Session.new(
        glob, to: :markdown, interval: 1.0, debounce: 0.1,
              sleeper: sleeper, clock: clock
      )
      ticks << -> { File.write(a, "Only document, edited once.\n") }
      ticks << -> { File.write(a, "Only document, edited twice.\n") }

      results = session.run(passes: 1)

      expect(results.length).to eq(2)
      expect(results.last.changed).to eq([a])
      expect(ticks.length).to eq(1)
    end

    it 'polls an included fragment the globs do not match' do
      part = write('docs/part.adoc', "Shared fragment.\n")
      doc = write('docs/guide-manual.adoc', "= Manual\n\ninclude::part.adoc[]\n")
      sleeper, clock, ticks, _bursts, _sleeps = scripted
      session = described_class::Session.new(
        File.join(dir, 'docs', 'guide*.adoc'), to: :html, output_dir: out_dir,
                                               interval: 1.0, debounce: 0.1, sleeper: sleeper, clock: clock
      )
      ticks << -> { File.write(part, "Shared fragment, edited.\n") }

      results = session.run(stop: -> { ticks.empty? })

      expect(results[0].rebuilt).to eq([doc])
      expect(results[1].changed).to eq([part])
      expect(results[1].reparse).to eq([doc, part].sort)
      expect(File.read(File.join(out_dir, 'guide-manual.html')))
        .to include('Shared fragment, edited.')
    end
  end

  describe '.run_once' do
    it 'builds everything the globs match and writes the outputs' do
      a, b, c = write_corpus

      result = described_class.run_once(glob, to: :html, output_dir: out_dir)

      expect(result.rebuilt).to eq([a, b, c].sort)
      expect(result.outputs.map(&:path)).to eq(
        [a, b, c].map { |path| File.join(out_dir, "#{File.basename(path, '.adoc')}.html") }.sort
      )
      expect(File.read(File.join(out_dir, 'b.html'))).to include('Shared notice text.')
      expect(result.failed?('error')).to be(false)
    end

    it 'lints rebuilt files and gates on --fail-on' do
      write('a.adoc', "Just a paragraph.\n")

      result = described_class.run_once(glob, to: :markdown, lint: true)

      expect(result.diagnostics.map(&:code)).to include('ADOC002')
      expect(result.unformatted).to be_empty
      expect(result.failures).to be_empty
      expect(result.failed?('error')).to be(false)
      expect(result.failed?('warning')).to be(true)
      expect(result.failed?('any')).to be(true)
    end

    it 'reports non-canonical files without rewriting them' do
      write('a.adoc', "Just a paragraph.\n")
      b = write('b.adoc', "= Book\n\n\n\n\ninclude::a.adoc[]\n")
      before = File.read(b)

      result = described_class.run_once(glob, to: :markdown, fmt_check: true)

      expect(result.unformatted).to eq([b])
      expect(File.read(b)).to eq(before)
      expect(result.failures).to be_empty
      expect(result.failed?('error')).to be(true)
    end

    it 'records a conversion failure as data and fails the gate' do
      broken = write('broken.adoc', "= Broken\n\ninclude::missing.adoc[]\n")

      result = described_class.run_once(glob, to: :html)

      expect(result.rebuilt).to be_empty
      expect(result.failures.map(&:path)).to eq([broken])
      expect(result.failures.first.message).to include('missing.adoc')
      expect(result.failed?('error')).to be(true)
    end
  end

  describe Ceradoc::Watch::Options do
    it 'validates the target format, the poll cadence and --fail-on' do
      expect { described_class.new(to: nil) }
        .to raise_error(ArgumentError, /to:/)
      expect { described_class.new(to: :nope) }
        .to raise_error(ArgumentError, /writable/)
      expect { described_class.new(to: :html, fail_on: 'catastrophic') }
        .to raise_error(ArgumentError, /fail_on/)
      expect { described_class.new(to: :html, interval: 0) }
        .to raise_error(ArgumentError, /interval/)
      expect { described_class.new(to: :html, debounce: -1) }
        .to raise_error(ArgumentError, /debounce/)
    end
  end

  describe Ceradoc::Watch::Poller do
    it 'diffs stat signatures against the baseline and settles a burst' do
      a = write('a.adoc', "one\n")
      extra = write('elsewhere.txt', "out of glob\n")
      now = [0.0]
      sleeps = []
      sleeper = lambda do |seconds|
        sleeps << seconds
        now[0] += seconds
      end
      poller = described_class.new(File.join(dir, '*.adoc'), interval: 1.0, debounce: 0.1,
                                                             sleeper: sleeper, clock: -> { now[0] })
      poller.baseline!
      expect(poller.paths).to eq([File.expand_path(a)])

      File.write(a, "one, edited\n")
      expect(poller.changes).to eq([a])
      expect(poller.changes).to eq([a])
      expect(poller.wait).to eq([a])
      expect(poller.changes).to eq([])
      expect(sleeps.length).to eq(2)

      poller.watch([extra])
      File.write(extra, "out of glob, edited\n")
      expect(poller.paths).to include(File.expand_path(extra))
      expect(poller.settle(poller.changes)).to eq([File.expand_path(extra)])
      expect(poller.changes).to eq([])
    end
  end
end
