# frozen_string_literal: true

module Ceradoc
  module Roundtrip
    module Fuzz
      # Turns a Checker Failure on a mutant into a Finding (#715): the
      # classification kind, the signature path and the exception fields.
      module Classifier
        # What a format's grammar raises when input is not a document of that
        # format any more. The native grammars raise Parsanol::ParseFailed;
        # a Ruby lane raises its own <Format>::ParseError.
        REJECTIONS = %w[Parsanol::ParseFailed].freeze
        REJECTION_SUFFIX = 'ParseError'

        module_function

        # Whether the grammar rejected the mutant itself: the FIRST parse
        # raised the format's parse error, so the mutant is not a document of
        # that format and carries no round-trip property. A rejection of the
        # serialized output on re-parse is NOT a rejection — that is the
        # property — and stays a crash.
        #
        # @param failure [Failure]
        # @return [Boolean]
        def rejection?(failure)
          return false unless failure.stage == :parse

          name = exception(failure).first.to_s
          REJECTIONS.include?(name) || name.end_with?(REJECTION_SUFFIX)
        end

        # @param failure [Failure]
        # @return [String] one of Finding::KINDS. An exception anywhere is a
        #   crash; the :model stage is model_changed; a non-fixed-point
        #   canonical output is serialize_error.
        def kind(failure)
          return Finding::MODEL_CHANGED if failure.stage == :model
          return Finding::CRASH if failure.stage == :canonical && serialization_raised?(failure)

          failure.stage == :canonical ? Finding::SERIALIZE_ERROR : Finding::CRASH
        end

        # Checker's canonical stage reports an exception in its second
        # serialize with the path 'serialize' (see Checker#canonical_failure).
        def serialization_raised?(failure)
          failure.stage == :canonical && failure.path == 'serialize'
        end

        # @param kase [Case] the failing mutant
        # @param failure [Failure] the Checker failure for that mutant
        # @return [String] the #715 signature path: the first differing path
        #   from Ceradoc::Diff for a model_changed finding, the failure
        #   locator otherwise
        def path(kase, failure)
          return 'timeout' if failure.stage == :timeout
          return failure.path unless failure.stage == :model

          diff_path(kase) || failure.path
        end

        # The semantic diff path, when Ceradoc::Diff can name the change.
        def diff_path(kase)
          core = Ceradoc.parse(kase.text, format: kase.format)
          serialized = Ceradoc.serialize(core, to: kase.format)
          reparsed = Ceradoc.parse(serialized, format: kase.format)
          Ceradoc::Diff.compare(core, reparsed).changes.first&.path
        rescue StandardError
          nil
        end

        # @param failure [Failure]
        # @return [Array(String, String), Array(nil, String)] exception class
        #   and message; the class is nil when the failure was not a raise
        def exception(failure)
          message = failure.message.to_s
          match = message.match(/\A([A-Z][\w:]*(?:::[A-Z]\w*)*): (.*)\z/m)
          match ? [match[1], match[2]] : [nil, failure.message]
        end

        # Build the Finding for a failure observed on the mutant +kase+.
        #
        # @param kase [Case] the (mutated) case that failed
        # @param failure [Failure] Checker failure for +kase+
        # @param mutation [Symbol, String] the last applied operator
        # @param mutations [Array<Symbol, String>] retained operators
        # @param input [String] the mutant text
        # @return [Finding]
        def finding(kase:, failure:, mutation:, mutations:, input:)
          kind = kind(failure)
          path = path(kase, failure)
          exception_class, exception_message = exception(failure)
          Finding.new(
            signature: Fuzz.signature(format: kase.format.to_s, kind: kind,
                                      mutation: mutation.to_s, stage: failure.stage.to_s,
                                      path: path),
            kind: kind, format: kase.format.to_s, case_id: kase.id,
            mutation: mutation.to_s, stage: failure.stage.to_s, path: path,
            exception_class: exception_class, exception_message: exception_message,
            mutations: mutations.map(&:to_s), mutated_input: input
          )
        end

        # The signature a failure on +kase+ produces when the last applied
        # operator is +mutation+ (without building the whole Finding).
        #
        # @return [String]
        def signature_for(kase, failure, mutation)
          Fuzz.signature(format: kase.format.to_s, kind: kind(failure),
                         mutation: mutation.to_s, stage: failure.stage.to_s,
                         path: path(kase, failure))
        end
      end
    end
  end
end
