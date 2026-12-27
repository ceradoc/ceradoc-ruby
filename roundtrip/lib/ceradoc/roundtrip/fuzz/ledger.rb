# frozen_string_literal: true

require 'yaml'

module Ceradoc
  module Roundtrip
    module Fuzz
      # The hand-triaged ledger of non-crash fuzz findings (#715),
      # +roundtrip/fuzz_findings.yml+: signature => entry.
      #
      # An entry names the source case, the minimized input that reproduces
      # the signature, a note, and either the follow-up +issue:+ or
      # +fixed-in: <rev>+. The ledger is written by people only — a run never
      # adds to it — and it cannot rot: every entry is re-checked from its
      # recorded input (an active entry must still reproduce its signature, a
      # fixed-in entry must not).
      class Ledger
        FILE = File.join(Roundtrip::ROOT, 'fuzz_findings.yml')

        # @param entries [Hash{String=>Hash}] signature => entry
        def initialize(entries = YAML.safe_load_file(FILE) || {})
          @entries = entries
        end

        # @return [Hash{String=>Hash}] signature => entry
        attr_reader :entries

        # @return [Array<String>] every recorded signature
        def ids = @entries.keys

        # @return [Array<String>] signatures of entries without +fixed-in:+
        def active_ids = @entries.reject { |_, entry| entry.key?('fixed-in') }.keys

        # @return [Array<String>] signatures of entries retired by +fixed-in:+
        def fixed_ids = @entries.select { |_, entry| entry.key?('fixed-in') }.keys

        # @param signature [String]
        # @return [Boolean]
        def include?(signature) = @entries.key?(signature)

        # @param signature [String]
        # @return [Hash] the recorded entry
        def entry(signature) = @entries.fetch(signature)

        # Run signatures the ledger does not record yet: a non-crash finding
        # of the run whose signature is neither an active nor a fixed-in
        # entry. Reported for triage; never a failure on its own (a bounded
        # run's reach depends on the machine, so absence of an entry is not
        # evidence of a missed bug).
        #
        # @param signatures [Array<String>] the run's non-crash signatures
        # @return [Array<String>]
        def untriaged(signatures)
          (signatures - ids).sort
        end

        # The signatures whose reproduction state contradicts the ledger: an
        # active entry that no longer reproduces, or a fixed-in entry that
        # reproduces again. This is the deterministic ledger drift the fuzz
        # job fails on.
        #
        # @param checker [Checker] the round-trip checker
        # @param only [Symbol, nil] restrict to one format
        # @return [Array<String>]
        def rot(checker: Checker.new, only: nil)
          @entries.keys.filter_map do |signature|
            next if only && self.class.parts(signature)[:format] != only.to_s
            next unless contradicts?(signature, checker)

            signature
          end
        end

        # Whether the reproduction of +signature+ from its recorded input
        # contradicts the entry's state (active must reproduce; fixed-in must
        # not).
        #
        # @param signature [String]
        # @param checker [Checker]
        # @return [Boolean]
        def contradicts?(signature, checker = Checker.new)
          entry = @entries.fetch(signature)
          parts = self.class.parts(signature)
          kase = Case.new(entry.fetch('case'), parts[:format].to_sym,
                          entry.fetch('input'), 'fuzz_findings.yml')
          failure = checker.call(kase)
          reproduced = !failure.nil? && self.class.observed_parts(kase, failure) == parts.slice(:format, :kind, :stage, :path)
          entry.key?('fixed-in') ? reproduced : !reproduced
        end

        # The parts of a signature, as {Fuzz.signature} writes them.
        #
        # @param signature [String]
        # @return [Hash{Symbol=>String}]
        def self.parts(signature)
          format, kind, mutation, stage, path = signature.split(':', 5)
          { format: format, kind: kind, mutation: mutation, stage: stage, path: path }
        end

        # The reproduction state observed for a case: the signature fields a
        # Checker failure carries (the mutation kind comes from the ledger
        # key, since the input is re-checked directly).
        #
        # @param kase [Case]
        # @param failure [Failure]
        # @return [Hash{Symbol=>String}]
        def self.observed_parts(kase, failure)
          { format: kase.format.to_s, kind: Classifier.kind(failure),
            stage: failure.stage.to_s, path: Classifier.path(kase, failure) }
        end
      end
    end
  end
end
