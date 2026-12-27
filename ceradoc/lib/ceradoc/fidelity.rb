# frozen_string_literal: true

module Ceradoc
  # Fidelity report: what a conversion loses (#708).
  #
  # A conversion is a sequence of two CoreModel steps — the source is
  # parsed, the target is serialized — and the question the report
  # answers is whether that round through the target format preserved the
  # document's meaning. The answer is computed from the conversion
  # itself, never guessed:
  #
  #   1. parse the source with +from+ -> CoreModel A
  #   2. serialize A with +to+ -> the conversion output
  #   3. re-parse the output with +to+ -> CoreModel B
  #   4. {Ceradoc::Diff.compare} A with B; every change is a loss
  #
  # A `removed` change is `dropped`, a `changed` (or `moved`) change is
  # `downgraded`, and a target-side `added` element is `added` — reported,
  # but it does not make the conversion lossy. A conversion whose output
  # re-parses to the same CoreModel has `lossless: true` and no losses.
  #
  #   report = Ceradoc::Fidelity.report(adoc_text, from: :asciidoc, to: :markdown)
  #   report.lossless?             # => false
  #   report.losses.first.path     # => "header[1]"
  #   report.losses.first.treatment # => "dropped"
  #   report.to_json               # generated lutaml mapping
  #
  # When the target output cannot be re-parsed (an output-only format
  # such as `mirror_json`, a non-text serializer), the report says so
  # instead of guessing: `lossless` is nil and +note+ carries the reason.
  module Fidelity
    autoload :Loss, "#{__dir__}/fidelity/loss"
    autoload :Report, "#{__dir__}/fidelity/report"
    autoload :Reporter, "#{__dir__}/fidelity/reporter"
    autoload :Summary, "#{__dir__}/fidelity/summary"

    class << self
      # The fidelity report of a conversion.
      #
      # @param input [String, CoreModel::Base] the source text, or the
      #   CoreModel the conversion starts from (see {Ceradoc.parse})
      # @param from [Symbol, String] source format
      # @param to [Symbol, String] target format
      # @param output [String, Object, nil] the serialized output when the
      #   caller already produced it (for example with serialize options);
      #   when nil the source is serialized with default options
      # @param context [Ceradoc::Context]
      # @return [Ceradoc::Fidelity::Report]
      def report(input, from:, to:, output: nil, context: Ceradoc.context)
        source_format = context.normalize_format(from)
        target_format = context.normalize_format(to)
        source = source_core(input, source_format, context)
        output = Pipeline.serialize(source, to: target_format, context: context) if output.nil?

        Reporter.new(context).report(source, output, from: source_format, to: target_format)
      end

      private

      def source_core(input, format, context)
        return input if input.is_a?(CoreModel::Base)

        Pipeline.parse(input.to_s, format: format, context: context)
      end
    end
  end
end
