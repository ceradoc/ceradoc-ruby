# frozen_string_literal: true

module Ceradoc
  # Semantic document fingerprint (#767).
  #
  # A byte hash of a document changes when the document is reformatted, or
  # converted to another format, without its meaning changing. The
  # fingerprint is an identity over the CoreModel instead: a SHA-256 digest
  # of the canonical serialization of the model tree with the volatile
  # position attributes the semantic diff ignores (at minimum `source_line`)
  # removed, so
  #
  # * the same document always has the same fingerprint;
  # * a formatting-only change (whitespace, blank-line runs, rewrapping)
  #   leaves the fingerprint unchanged;
  # * a document and its converted form in another format have the same
  #   fingerprint when the conversion is meaning-preserving (the two sides
  #   land on an equal CoreModel — the same hub equality the semantic diff
  #   tests with {Ceradoc::Diff.compare});
  # * a content change changes the fingerprint.
  #
  # The digest reuses the canonical model reduction of
  # {Ceradoc::SourceGraph::ModelDigest}: attribute declaration order, no
  # object ids, no hash-order dependence, positional bookkeeping excluded.
  #
  #   Ceradoc.fingerprint("= Doc\n\nBody.\n", from: :asciidoc)
  #   Ceradoc.fingerprint(doc)                 # a CoreModel
  #   Ceradoc.fingerprint("manual.adoc")       # a path, format detected
  #   Ceradoc::Fingerprint.of(text, from: :markdown)
  #
  # {Ceradoc::Diff} can be seen as the delta between two documents; the
  # fingerprint is their identity.
  module Fingerprint
    autoload :Command, "#{__dir__}/fingerprint/command"
    autoload :Entry, "#{__dir__}/fingerprint/entry"
    autoload :Report, "#{__dir__}/fingerprint/report"

    class << self
      # The semantic fingerprint of a document.
      #
      # @param input [CoreModel::Base, String] a CoreModel, source text (pass
      #   +from+) or a file path (the format is detected from the extension
      #   unless +from+ overrides it)
      # @param from [Symbol, String, nil] format of +input+
      # @param context [Ceradoc::Context]
      # @return [String] lowercase hexadecimal SHA-256 digest
      # @raise [ArgumentError] when +input+ is text and +from+ is not given
      def of(input, from: nil, context: Ceradoc.context)
        digest(core(input, from, context))
      end
      alias call of

      private

      # SHA-256 over the canonical CoreModel reduction. The reduction
      # excludes the volatile position attributes (source_line), so a
      # reformat or a lossless conversion lands on the same digest.
      def digest(document)
        SourceGraph::ModelDigest.of(document)
      end

      # Coerce the input to a CoreModel: a CoreModel passes through, a file
      # path is parsed in its detected format (or the given one), anything
      # else is source text of the given format.
      def core(input, format, context)
        return input if input.is_a?(CoreModel::Base)

        raise ArgumentError, "expected a CoreModel or String, got #{input.class}" unless input.is_a?(String)

        format = context.normalize_format(format) if format
        return Pipeline.parse_file(input, format: format, context: context) if path?(input)
        raise ArgumentError, 'text input needs a format (from:)' unless format

        Pipeline.parse(input, format: format, context: context)
      end

      def path?(input)
        input.is_a?(String) && File.exist?(input)
      rescue ArgumentError
        false
      end
    end
  end
end
