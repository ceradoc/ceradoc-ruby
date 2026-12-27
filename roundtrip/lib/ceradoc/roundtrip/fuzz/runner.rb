# frozen_string_literal: true

module Ceradoc
  module Roundtrip
    module Fuzz
      # Runs one bounded fuzz session (#715).
      #
      # Seeds are visited in the deterministic order of {Fuzz.seeds}; for
      # every seed a chain of seeded mutations is applied and each mutant is
      # put through the round-trip Checker. The first failing mutant of a
      # seed is classified, minimized and recorded under its signature; the
      # seed is then done. A seed that already fails the harness is skipped —
      # its mutants say nothing new and known_failures.yml owns it. A mutant
      # the grammar rejects outright is counted (Findings#rejected) and the
      # chain goes on: it is no longer a document of that format.
      #
      # The wall-clock budget is checked before each mutation and before each
      # seed, so an unlimited budget (nil) makes the whole run — and its JSON
      # — depend on the seed alone.
      class Runner
        MUTANT_ORIGIN = 'fuzz mutant'

        # @param format [Symbol, nil] restrict to one format; nil for all
        # @param seeds [Array<Case>, nil] seeds to fuzz; nil for {Fuzz.seeds}
        # @param budget_seconds [Numeric, nil] wall-clock budget, nil unlimited
        # @param seed [Integer] master seed
        # @param mutations_per_seed [Integer] mutations applied per seed
        def initialize(format: nil, seeds: nil, budget_seconds: Fuzz::DEFAULT_BUDGET,
                       seed: Fuzz::DEFAULT_SEED, mutations_per_seed: Fuzz::DEFAULT_MUTATIONS,
                       checker: Checker.new)
          @format = format&.to_sym
          @seeds = seeds || Fuzz.seeds(format: @format)
          @budget_seconds = budget_seconds
          @seed = seed
          @mutations_per_seed = mutations_per_seed
          @checker = checker
        end

        # @return [Findings]
        def call
          @started = clock
          @checked = 0
          @rejected = 0
          @skipped_seeds = 0
          @exhausted = false
          found = {}

          @seeds.each do |kase|
            break if out_of_budget

            if @checker.call(kase)
              @skipped_seeds += 1
              next
            end

            break if fuzz_seed(kase, found) == :out_of_budget
          end

          Findings.new(
            seed: @seed, format: @format&.to_s, budget_seconds: @budget_seconds,
            mutations_per_seed: @mutations_per_seed, checked: @checked,
            rejected: @rejected, skipped_seeds: @skipped_seeds, exhausted: @exhausted,
            findings: found.values.sort_by(&:signature)
          )
        end

        private

        # @return [Symbol, nil] :out_of_budget when the budget ended the seed
        def fuzz_seed(kase, found)
          key = Fuzz.derive(@seed, kase.id)
          text = kase.text
          steps = []

          @mutations_per_seed.times do |step|
            return :out_of_budget if out_of_budget

            mutation = Mutator.new(Random.new(Fuzz.derive(key, step))).apply(text)
            text = mutation.text
            steps << { index: step, operator: mutation.operator }
            @checked += 1

            failure = @checker.call(mutant(kase, text))
            if failure && Classifier.rejection?(failure)
              @rejected += 1
              next
            end
            next unless failure

            record(kase, key, text, steps, failure, found)
            return nil
          end
          nil
        end

        def record(kase, key, text, steps, failure, found)
          target = Classifier.signature_for(mutant(kase, text), failure, steps.last[:operator])
          return if found.key?(target)

          minimizer = Minimizer.new(reproduce: reproducer(kase, key, target))
          retained = minimizer.minimize(steps.map { |step| step[:index] })
          minimized, operators = replay(kase.text, key, retained)
          minimized_case = mutant(kase, minimized)
          finding = Classifier.finding(
            kase: minimized_case, failure: @checker.call(minimized_case),
            mutation: operators.last, mutations: operators, input: minimized
          )
          found[finding.signature] ||= finding
        end

        # A step subset reproduces the finding when its mutant fails the
        # Checker with the same signature. An empty subset is the seed text,
        # which the harness already accepted.
        def reproducer(kase, key, target)
          lambda do |indexes|
            text, operators = replay(kase.text, key, indexes)
            next false if operators.empty?

            failure = @checker.call(mutant(kase, text))
            failure && Classifier.signature_for(mutant(kase, text), failure,
                                                operators.last) == target
          end
        end

        # Re-apply the given mutation steps to a text: every step's generator
        # is derived from (seed, case, step), so a subset replays exactly.
        #
        # @return [Array(String, Array<Symbol>)] the text and the operators
        #   actually applied (a step whose operator cannot apply to the
        #   current text falls through to the next of its rotation)
        def replay(text, key, indexes)
          operators = []
          indexes.each do |index|
            mutation = Mutator.new(Random.new(Fuzz.derive(key, index))).apply(text)
            text = mutation.text
            operators << mutation.operator
          end
          [text, operators]
        end

        def mutant(kase, text)
          Case.new(kase.id, kase.format, text, MUTANT_ORIGIN)
        end

        def out_of_budget
          return false unless @budget_seconds

          expired = (clock - @started) >= @budget_seconds
          @exhausted = true if expired
          expired
        end

        def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
    end
  end
end
