# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Roundtrip
    # Seeded mutation fuzzer over the round-trip corpus (#715).
    #
    # The sealed corpus and the adversarial vectors pin the inputs people
    # thought of. This probes the space between them: for every seed case a
    # seeded chain of small mutations is applied and each mutant is put
    # through the round-trip Checker.
    #
    #   findings = Ceradoc::Roundtrip::Fuzz.run(format: :asciidoc,
    #                                            budget_seconds: 60, seed: 1)
    #   findings.crashes       #=> findings that raised
    #   findings.to_json       #=> the typed findings document
    #
    # A failure is classified (Fuzz::Finding::KINDS), deduplicated by
    # signature and minimized (Fuzz::Minimizer). The run is deterministic for
    # a fixed seed and an unbounded budget; a time budget cuts the seed list
    # short at seed boundaries.
    module Fuzz
      autoload :Classifier, 'ceradoc/roundtrip/fuzz/classifier'
      autoload :Finding, 'ceradoc/roundtrip/fuzz/finding'
      autoload :Findings, 'ceradoc/roundtrip/fuzz/findings'
      autoload :Ledger, 'ceradoc/roundtrip/fuzz/ledger'
      autoload :Minimizer, 'ceradoc/roundtrip/fuzz/minimizer'
      autoload :Mutator, 'ceradoc/roundtrip/fuzz/mutator'
      autoload :Runner, 'ceradoc/roundtrip/fuzz/runner'

      # Fixed default seed and budget of the CI fuzz job (roundtrip.yml).
      DEFAULT_SEED = 20_261_227
      DEFAULT_BUDGET = 60
      DEFAULT_MUTATIONS = 4

      # Case origins of the small generated seeds (Fuzz.seeds orders them
      # before the file corpus so a short budget covers them deterministically).
      GENERATED_ORIGINS = ['edge case', 'adversarial vector corpus'].freeze

      module_function

      # Apply one seeded mutation to a text (#715).
      #
      # @param text [String]
      # @param rng [Random] the seeded generator choosing the mutation
      # @return [String] the mutated text
      def mutate(text, rng)
        Mutator.new(rng).apply(text).text
      end

      # Run one bounded fuzz session.
      #
      # @param format [Symbol, nil] restrict to one format; nil for all
      # @param seeds [Array<Case>, nil] seeds to fuzz; nil for {seeds}
      # @param budget_seconds [Numeric, nil] wall-clock budget; nil is unlimited
      # @param seed [Integer] master seed; the same seed replays the same plan
      # @param mutations_per_seed [Integer] mutations applied to each seed
      # @param checker [Checker] the round-trip checker (real by default)
      # @return [Findings]
      def run(format: nil, seeds: nil, budget_seconds: DEFAULT_BUDGET,
              seed: DEFAULT_SEED, mutations_per_seed: DEFAULT_MUTATIONS,
              checker: Checker.new)
        Runner.new(format: format, seeds: seeds, budget_seconds: budget_seconds,
                   seed: seed, mutations_per_seed: mutations_per_seed,
                   checker: checker).call
      end

      # The default seed set: the corpus cases and the adversarial vectors of
      # the format, generated seeds first, every group sorted by id. The
      # fuzzer mutates text and checks parse -> serialize -> parse stability,
      # so binary container corpus cases (ODT, DOCX) are outside it.
      #
      # @param format [Symbol, nil]
      # @return [Array<Case>]
      def seeds(format: nil)
        (Corpus.cases(format: format) + Vector::Adversarial.all)
          .select { |kase| Roundtrip::FORMATS.include?(kase.format) }
          .select { |kase| format.nil? || kase.format == format }
          .uniq(&:id)
          .sort_by { |kase| [generated?(kase) ? 0 : 1, kase.id] }
      end

      # @param kase [Case]
      # @return [Boolean] whether the case is a small generated seed
      def generated?(kase)
        GENERATED_ORIGINS.include?(kase.origin)
      end

      # A deterministic 64-bit integer from a seed and tokens (FNV-1a).
      # String#hash is salted per process, so it cannot seed a replayable run.
      #
      # @param seed [Integer]
      # @param tokens [Array<Object>] e.g. the case id and the step index
      # @return [Integer]
      def derive(seed, *tokens)
        [seed, *tokens].join(':').each_byte.reduce(0xcbf29ce484222325) do |hash, byte|
          ((hash ^ byte) * 0x100000001b3) & 0xffffffffffffffff
        end
      end

      # The dedup key of a finding: format, kind, mutation kind, stage and
      # first differing path.
      #
      # @return [String]
      def signature(format:, kind:, mutation:, stage:, path:)
        [format, kind, mutation, stage, path].join(':')
      end
    end
  end
end
