# frozen_string_literal: true

module Ceradoc
  module Selagraph
    # Selagraph lint rules (#671). Each rule checks the Selagraph model tree
    # — never the source text. RULES is a declaration a Context's lint
    # registry picks up; adding a rule is adding one file under lint/ plus
    # its autoload here.
    #
    # The semantic vocabulary a document works against is the one its own
    # `module` blocks declare ({Ceradoc::Selagraph::Vocabulary}). A module a
    # document only `use`s is opaque to the linter — it may be authored in
    # another file — so no rule guesses at its contents.
    #
    # Severities are declared per rule as SEVERITY and restated in
    # docs/_references/formatting-linting.adoc. A policy layer may override
    # them (Lint::Policy.resolve) — the value here is the default.
    module Lint
      autoload :BlockTypes, "#{__dir__}/lint/block_types"
      autoload :SlotCardinality, "#{__dir__}/lint/slot_cardinality"
      autoload :Interpolations, "#{__dir__}/lint/interpolations"
      # SEL004 — a typed section conforms to its declared type (title,
      # required content, allowed content), driven by the declared module
      # through the shared {Conformance} checker.
      autoload :Conformance, "#{__dir__}/lint/conformance"

      RULES = [BlockTypes, SlotCardinality, Interpolations, Conformance].freeze

      # A rule set bound to +vocabulary+ (the declared module vocabulary)
      # for running through the generic {Ceradoc::Lint::Runner}. The runner
      # accepts rule instances, so a document linted against an externally
      # declared module sees the same rules as one that declares the module
      # itself.
      def self.rules_for(vocabulary)
        RULES.map { |rule| rule.new(vocabulary: vocabulary) }
      end
    end
  end
end
