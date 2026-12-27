# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Roundtrip
    module Fuzz
      # The findings of one fuzz session as ONE document (#715): the run
      # parameters, the work counters and the ordered findings. A lutaml
      # model — the JSON mapping, loading and equality are generated from
      # the declarations; no hand-rolled to_h, ever.
      #
      # @example
      #   findings = Ceradoc::Roundtrip::Fuzz.run(format: :asciidoc, seed: 1)
      #   findings.crashes                  # => []
      #   findings.findings.first.signature # => "asciidoc:model_changed:..."
      #   Findings.from_json(findings.to_json) == findings  # => true
      class Findings < Lutaml::Model::Serializable
        attribute :seed, :integer
        attribute :format, :string
        attribute :budget_seconds, :integer
        attribute :mutations_per_seed, :integer
        attribute :checked, :integer, default: -> { 0 }
        attribute :rejected, :integer, default: -> { 0 }
        attribute :skipped_seeds, :integer, default: -> { 0 }
        attribute :exhausted, :boolean, default: -> { false }
        attribute :findings, Finding, collection: true, default: -> { [] }

        # The collection is always on the wire — a clean run emits
        # {"findings": []} — so every document parses back into Findings.
        json do
          map :seed, to: :seed
          map :format, to: :format
          map :budget_seconds, to: :budget_seconds
          map :mutations_per_seed, to: :mutations_per_seed
          map :checked, to: :checked
          map :rejected, to: :rejected
          map :skipped_seeds, to: :skipped_seeds
          map :exhausted, to: :exhausted
          map :findings, to: :findings, render_empty: :as_empty
        end

        # @return [Array<Finding>]
        def crashes = findings.select(&:crash?)

        # @return [Array<Finding>]
        def model_changed = findings.select(&:model_changed?)

        # @return [Array<Finding>]
        def serialize_errors = findings.select(&:serialize_error?)

        # @return [Array<String>] every finding signature, in document order
        def signatures = findings.map(&:signature)

        # The summary and the findings, one line each.
        #
        # @return [String]
        def to_s
          budget = budget_seconds ? "#{budget_seconds}s" : 'unlimited'
          head = "fuzz seed=#{seed} format=#{format || 'all'} budget=#{budget} " \
                 "mutations=#{mutations_per_seed}: checked #{checked} mutants, " \
                 "#{findings.size} finding(s) " \
                 "(#{crashes.size} crash, #{model_changed.size} model_changed, " \
                 "#{serialize_errors.size} serialize_error)"
          head += ", #{skipped_seeds} seed(s) skipped (they fail the harness already)"
          head += ", #{rejected} mutant(s) rejected by the grammar" if rejected.positive?
          head += ', budget exhausted before every seed was fuzzed' if exhausted
          ([head] + findings.map { |finding| "  #{finding}" }).join("\n")
        end
      end
    end
  end
end
