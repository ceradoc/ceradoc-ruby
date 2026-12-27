# frozen_string_literal: true

module Ceradoc
  module Watch
    # What one pass did. A frozen value object the CLI reports from and
    # a spec asserts on; `failed?` is the `--once` exit gate.
    Result = Struct.new(:changed, :reparse, :rebuilt, :outputs, :removed,
                        :failures, :diagnostics, :unformatted, :reused,
                        :duration, keyword_init: true) do
      # The output written for +source+, if any was written.
      #
      # @param source [String] a rebuilt source path
      # @return [Output, nil]
      def output_for(source)
        outputs.find { |output| output.source == source }
      end

      # The findings at or above +fail_on+ — the ones a `--once` run
      # answers for. +fail_on+ names the lowest failing severity
      # (`error`, `warning`, `info`, `hint`), or `any` for every finding:
      # the rule `ceradoc lint --fail_on` applies. A diagnostic of a
      # severity the model does not know never fails, as in lint.
      #
      # @param fail_on [String] lowest failing severity, or `any`
      # @return [Array<Ceradoc::Lint::Diagnostic>]
      def failing_diagnostics(fail_on = Options::DEFAULT_FAIL_ON)
        index = threshold_index(fail_on)
        return diagnostics if index.nil?

        diagnostics.select { |diagnostic| at_or_above?(diagnostic, index) }
      end

      # Whether the pass must fail a `--once` run: any conversion
      # failure or non-canonical file fails outright, and so does any
      # {#failing_diagnostics}.
      #
      # @param fail_on [String] lowest failing severity, or `any`
      # @return [Boolean]
      def failed?(fail_on = Options::DEFAULT_FAIL_ON)
        !(failures.empty? && unformatted.empty?) || failing_diagnostics(fail_on).any?
      end

      private

      # The severity index of +fail_on+ (0 = error), or nil when every
      # finding fails: `any`, blank, or a name the model does not know.
      def threshold_index(fail_on)
        name = fail_on.to_s
        return nil if name.empty? || name == Options::FAIL_ON_ANY

        Ceradoc::Lint::Diagnostic::SEVERITIES.index(name)
      end

      def at_or_above?(diagnostic, index)
        rank = Ceradoc::Lint::Diagnostic::SEVERITIES.index(diagnostic.severity.to_s)
        rank && rank <= index
      end
    end
  end
end
