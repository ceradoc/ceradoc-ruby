# frozen_string_literal: true

require_relative 'spec_helper'

# The seeded round-trip mutation fuzzer (#715, docs/_references/fuzzing.adoc):
# determinism, each mutation operator's documented effect, minimization, the
# findings document, and the hand-triaged ledger (roundtrip/fuzz_findings.yml)
# reproduced from its recorded input.
RSpec.describe Ceradoc::Roundtrip::Fuzz do
  wanted = ENV['ROUNDTRIP_FORMAT']&.to_sym
  let(:checker) { Ceradoc::Roundtrip::Checker.new }

  describe '.derive' do
    it 'folds its tokens into a stable 64-bit integer' do
      expect(described_class.derive(1, 'asciidoc:edge/table', 0)).to eq(6_562_362_342_133_480_413)
      expect(described_class.derive(1, 'asciidoc:edge/table', 1))
        .not_to eq(described_class.derive(1, 'asciidoc:edge/table', 0))
      expect(described_class.derive(2, 'asciidoc:edge/table', 0))
        .not_to eq(described_class.derive(1, 'asciidoc:edge/table', 0))
    end
  end

  describe '.mutate' do
    let(:text) { "= T\n\ntext *bold*\n" }

    it 'applies one seeded mutation, replayable by the seed' do
      first = described_class.mutate(text, Random.new(1))
      second = described_class.mutate(text, Random.new(1))
      other = described_class.mutate(text, Random.new(2))

      expect(second).to eq(first)
      expect(first).not_to eq(text)
      expect(other).not_to eq(first)
    end
  end

  describe '.seeds' do
    it 'visits the generated seeds first and every group sorted by id' do
      seeds = described_class.seeds(format: :asciidoc)
      generated, corpus = seeds.partition { |kase| described_class.generated?(kase) }

      expect(generated).not_to be_empty
      expect(corpus).not_to be_empty
      expect(seeds.first(generated.size)).to eq(generated)
      expect(generated.map(&:id)).to eq(generated.map(&:id).sort)
      expect(corpus.map(&:id)).to eq(corpus.map(&:id).sort)
    end
  end

  describe Ceradoc::Roundtrip::Fuzz::Mutator do
    sample = "= Title\n\nSome *bold* text.\n\n----\ncode line\n----\n\n* a\n"
    expectations = {
      insert_line: "= Title\n\nSome *bold* text.\n\n----\ninserted text\ncode line\n----\n\n* a\n",
      delete_line: "= Title\n\nSome *bold* text.\n\n----\n----\n\n* a\n",
      duplicate_line: "= Title\n\nSome *bold* text.\n\n----\ncode line\ncode line\n----\n\n* a\n",
      reorder_lines: "= Title\n\nSome *bold* text.\n\n----\n----\ncode line\n\n* a\n",
      markup_punctuation: "= Title\n-\nSome *bold* text.\n\n----\ncode line\n----\n\n* a\n",
      indentation: "= Title\n\nSome *bold* text.\n\n----\ncode line\n----\n\n  * a\n",
      block_attribute: "= Title\n\nSome *bold* text.\n\n----\ncode line\n----\n\n[quote]\n* a\n",
      list_marker: "= Title\n\nSome *bold* text.\n\n----\ncode line\n----\n\n1. * a\n",
      table_row: "= Title\n\nSome *bold* text.\n\n----\n| a | b |\ncode line\n----\n\n* a\n",
      unicode_punctuation: "= Title\n\nSome *bold* text.\n\n----\ncode… line\n----\n\n* a\n",
      truncate_block: "= Title\n\nSome *bold* text.\n\n----\ncode line\n"
    }

    it 'registers every documented operator' do
      expect(described_class::OPERATORS).to eq(expectations.keys)
    end

    expectations.each do |operator, expected|
      it "changes the text with #{operator} the documented way (seeded)" do
        actual = described_class.new(Random.new(1)).apply_operator(operator, sample)

        expect(actual).to eq(expected)
        expect(actual).not_to eq(sample)
      end
    end

    it 'falls through the seeded rotation to an operator that applies' do
      ['', 'single line', sample].each do |text|
        result = described_class.new(Random.new(3)).apply(text)

        expect(described_class::OPERATORS).to include(result.operator)
        expect(result.text).not_to eq(text)
      end
    end

    it 'returns nil from an operator that cannot apply to the text' do
      mutator = described_class.new(Random.new(1))

      expect(mutator.apply_operator(:delete_line, '')).to be_nil
      expect(mutator.apply_operator(:reorder_lines, "same\nsame\n")).to be_nil
      expect(mutator.apply_operator(:truncate_block, "no delimiter here\n")).to be_nil
    end
  end

  describe Ceradoc::Roundtrip::Fuzz::Classifier do
    def failure(stage, path: 'p', message: 'm')
      Ceradoc::Roundtrip::Failure.new('x', stage, path, 'snippet', message)
    end

    it 'classifies an exception in any stage as a crash' do
      expect(described_class.kind(failure(:parse))).to eq('crash')
      expect(described_class.kind(failure(:serialize))).to eq('crash')
      expect(described_class.kind(failure(:reparse))).to eq('crash')
      expect(described_class.kind(failure(:timeout))).to eq('crash')
    end

    it 'classifies a model difference as model_changed' do
      expect(described_class.kind(failure(:model))).to eq('model_changed')
    end

    it 'classifies a non-fixed-point canonical output as serialize_error' do
      expect(described_class.kind(failure(:canonical, path: 'line 2'))).to eq('serialize_error')
    end

    it 'classifies a serialize raise during the canonical pass as a crash' do
      expect(described_class.kind(failure(:canonical, path: 'serialize'))).to eq('crash')
    end

    it 'extracts the exception class and message from a failure' do
      expect(described_class.exception(failure(:parse, message: 'ArgumentError: boom')))
        .to eq(%w[ArgumentError boom])
      expect(described_class.exception(failure(:timeout, message: 'parse/serialize did not finish in time')))
        .to eq([nil, 'parse/serialize did not finish in time'])
    end

    it 'recognises a grammar rejection of the mutant, and only on the first parse' do
      native = failure(:parse, message: 'Parsanol::ParseFailed: Failed to match: expected one of [...]')
      ruby_lane = failure(:parse, message: 'Ceradoc::Latex::ParseError: not a document')
      reparse = failure(:reparse, message: 'Parsanol::ParseFailed: Failed to match')
      defect = failure(:parse, message: 'NoMethodError: undefined method for nil')

      expect(described_class.rejection?(native)).to be(true)
      expect(described_class.rejection?(ruby_lane)).to be(true)
      expect(described_class.rejection?(reparse)).to be(false)
      expect(described_class.rejection?(defect)).to be(false)
    end
  end

  describe 'a run' do
    # The only examples here that parse: they stay in the adoc lane, because
    # an adoc native parse ahead of another lane's parses is the
    # cross-format pollution vector_spec guards against.
    next unless wanted.nil? || wanted == :asciidoc

    let(:seed_case) do
      Ceradoc::Roundtrip::Case.new('asciidoc:edge/table', :asciidoc, "|===\n|a |b\n\n|1 |2\n|===\n", 'edge case')
    end
    let(:options) do
      { format: :asciidoc, seeds: [seed_case], budget_seconds: nil,
        seed: described_class::DEFAULT_SEED, mutations_per_seed: 4 }
    end

    it 'reproduces the identical findings JSON for the same seed' do
      # The real edge/table seed no longer produces a finding (the #719-#723
      # fixes closed what its mutations hit), so a probe supplies the finding
      # the determinism check compares.
      probe = Class.new do
        def call(kase)
          return nil unless kase.text.include?('alpha beta gamma')

          Ceradoc::Roundtrip::Failure.new(kase.id, :parse, 'probe', 'snippet', 'probe failure')
        end
      end.new
      seeds = [Ceradoc::Roundtrip::Case.new('asciidoc:probe', :asciidoc,
                                            "alpha\nbeta\ngamma\ndelta\nepsilon\n", 'probe')]
      probe_options = { format: :asciidoc, seeds: seeds, budget_seconds: nil,
                        seed: 7, mutations_per_seed: 4, checker: probe }

      first = described_class.run(**probe_options)
      second = described_class.run(**probe_options)

      expect(first.to_json).to eq(second.to_json)
      expect(first.findings).not_to be_empty
    end

    it 'round-trips the findings document through the generated JSON mapping' do
      findings = described_class.run(**options)

      expect(Ceradoc::Roundtrip::Fuzz::Findings.from_json(findings.to_json)).to eq(findings)
    end

    it 'exhausts a zero budget before starting' do
      result = described_class.run(format: :asciidoc, seeds: [seed_case], budget_seconds: 0,
                                   seed: 1, mutations_per_seed: 3)

      expect(result).to have_attributes(checked: 0, findings: [], exhausted: true)
    end
  end

  describe 'a rejected mutant' do
    it 'counts the grammar rejection and records no finding' do
      probe = Class.new do
        def call(kase)
          return nil unless kase.text.include?('alpha beta gamma')

          Ceradoc::Roundtrip::Failure.new(kase.id, :parse, 'probe', 'snippet',
                                          'Parsanol::ParseFailed: Failed to match')
        end
      end.new
      seeds = [Ceradoc::Roundtrip::Case.new('asciidoc:probe', :asciidoc,
                                            "alpha\nbeta\ngamma\ndelta\nepsilon\n", 'probe')]

      result = described_class.run(format: :asciidoc, seeds: seeds, budget_seconds: nil,
                                   seed: 7, mutations_per_seed: 4, checker: probe)

      expect(result.findings).to eq([])
      expect(result.rejected).to be_positive
      expect(result.checked).to eq(4)
    end
  end

  describe 'minimization' do
    describe Ceradoc::Roundtrip::Fuzz::Minimizer do
      it 'drops the steps that do not contribute to the finding' do
        reproduce = ->(indexes) { indexes.include?(1) && indexes.include?(3) }

        expect(described_class.new(reproduce: reproduce).minimize([0, 1, 2, 3])).to eq([1, 3])
      end

      it 'keeps every contributing step in its application order' do
        reproduce = ->(indexes) { indexes.include?(0) && indexes.include?(2) }

        expect(described_class.new(reproduce: reproduce).minimize([0, 1, 2])).to eq([0, 2])
      end

      it 'reduces a single contributing step to itself' do
        reproduce = ->(indexes) { indexes.include?(2) }

        expect(described_class.new(reproduce: reproduce).minimize([0, 1, 2])).to eq([2])
      end
    end

    it 'records only the contributing mutations of a fuzz finding' do
      probe = Class.new do
        def call(kase)
          return nil unless kase.text.include?('alpha beta gamma')

          Ceradoc::Roundtrip::Failure.new(kase.id, :parse, 'probe', 'snippet', 'probe failure')
        end
      end.new
      seeds = [Ceradoc::Roundtrip::Case.new('asciidoc:probe', :asciidoc,
                                            "alpha\nbeta\ngamma\ndelta\nepsilon\n", 'probe')]

      result = described_class.run(format: :asciidoc, seeds: seeds, budget_seconds: nil,
                                   seed: 7, mutations_per_seed: 4, checker: probe)

      expect(result.findings.size).to eq(1)
      expect(result.findings.first.mutations).to eq(['insert_line'])
      expect(result.findings.first.mutated_input).to include('alpha beta gamma')
      expect(result.findings.first.kind).to eq('crash')
    end
  end

  describe Ceradoc::Roundtrip::Fuzz::Ledger do
    ledger = described_class.new
    seed_ids = Ceradoc::Roundtrip::Fuzz.seeds.map(&:id)

    it 'names only seeds that exist in the corpus' do
      expect(ledger.entries.values.map { |entry| entry.fetch('case') } - seed_ids).to eq([])
    end

    it 'records a note and an owner (issue or fixed-in) for every entry' do
      ledger.entries.each do |signature, entry|
        expect(entry.fetch('note')).to be_a(String), "#{signature} has no note"
        expect(entry.key?('issue') ^ entry.key?('fixed-in'))
          .to be(true), "#{signature} needs an issue: or a fixed-in:"
      end
    end

    it 'splits a signature into its five parts' do
      expect(described_class.parts('asciidoc:model_changed:list_marker:model:section[1]')).to eq(
        format: 'asciidoc', kind: 'model_changed', mutation: 'list_marker',
        stage: 'model', path: 'section[1]'
      )
    end

    it 'does not contradict the recorded state of any entry' do
      ledger.entries.each_key do |signature|
        parts = described_class.parts(signature)
        next if wanted && parts[:format].to_sym != wanted

        entry = ledger.entry(signature)
        expected = entry.key?('fixed-in') ? "is fixed-in #{entry['fixed-in']} but reproduces" : 'does not reproduce'

        expect(ledger.contradicts?(signature, checker)).to be(false), "#{signature} #{expected}"
      end
    end

    it 'reports untriaged run signatures without making them drift' do
      signature = 'asciidoc:model_changed:new:model:section[1]'

      expect(ledger.untriaged([signature])).to eq([signature])
      expect(ledger.untriaged(ledger.active_ids)).to eq([])
    end

    it 'reports rot for an active entry whose input no longer reproduces' do
      sample = described_class.new(
        'asciidoc:model_changed:list_marker:model:section[1]' => {
          'case' => 'asciidoc:edge/table', 'input' => "not the recorded input\n",
          'note' => 'n', 'issue' => 'https://example.test/1'
        }
      )

      expect(sample.rot).to eq(['asciidoc:model_changed:list_marker:model:section[1]'])
    end

    it 'reports rot for a fixed-in entry that reproduces again' do
      signature = 'asciidoc:model_changed:list_marker:model:list_block[1]/list_item[1]'
      # The recorded input no longer reproduces (#721 fixed it), so a probe
      # supplies the failure that contradicts the fixed-in state.
      probe = Class.new do
        def call(kase)
          Ceradoc::Roundtrip::Failure.new(kase.id, :model, 'list_block[1]/list_item[1]',
                                          'probe', 'probe failure')
        end
      end.new
      sample = described_class.new(
        signature => {
          'case' => 'asciidoc:adversarial/inline-escapes',
          'input' => "- Not bold: \\*text\\* and \\_underline\\_ stay literal.\n",
          'note' => 'n', 'fixed-in' => 'abc1234'
        }
      )

      expect(sample.rot(checker: probe)).to eq([signature])
    end
  end
end
