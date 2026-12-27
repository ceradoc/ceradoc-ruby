# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Roundtrip
    module Fuzz
      # One fuzz finding: a single mutated input that broke a round-trip
      # property of its seed case (#715). A lutaml model — serialization,
      # loading and equality are generated from the declarations; nothing is
      # hand-rolled.
      #
      # @!attribute signature
      #   @return [String] dedup key: format:kind:mutation:stage:path
      # @!attribute kind
      #   @return [String] one of {KINDS}: +crash+ (an exception in parse,
      #     serialize or reparse, or a timeout), +model_changed+ (the
      #     CoreModel differs on re-parse of the serialized output) or
      #     +serialize_error+ (the serialized output is not a fixed point)
      # @!attribute format
      #   @return [String] the source format
      # @!attribute case_id
      #   @return [String] the seed case the mutant was derived from
      # @!attribute mutation
      #   @return [String] the mutator operator of the last retained step
      # @!attribute stage
      #   @return [String] the Checker stage that failed (:parse, :serialize,
      #     :reparse, :model, :canonical, :timeout)
      # @!attribute path
      #   @return [String] the first differing path: the Ceradoc::Diff path
      #     for a model_changed finding, the failure locator otherwise
      # @!attribute exception_class
      #   @return [String, nil] the raised exception's class, when there was one
      # @!attribute exception_message
      #   @return [String, nil] the raised exception's message
      # @!attribute mutations
      #   @return [Array<String>] the mutation operators that remain after
      #     minimization, in the order applied
      # @!attribute mutated_input
      #   @return [String] the minimized mutant that reproduces the finding
      class Finding < Lutaml::Model::Serializable
        KINDS = %w[crash model_changed serialize_error].freeze
        CRASH = 'crash'
        MODEL_CHANGED = 'model_changed'
        SERIALIZE_ERROR = 'serialize_error'

        attribute :signature, :string
        attribute :kind, :string
        attribute :format, :string
        attribute :case_id, :string
        attribute :mutation, :string
        attribute :stage, :string
        attribute :path, :string
        attribute :exception_class, :string
        attribute :exception_message, :string
        attribute :mutations, :string, collection: true, default: -> { [] }
        attribute :mutated_input, :string

        json do
          map :signature, to: :signature
          map :kind, to: :kind
          map :format, to: :format
          map :case_id, to: :case_id
          map :mutation, to: :mutation
          map :stage, to: :stage
          map :path, to: :path
          map :exception_class, to: :exception_class
          map :exception_message, to: :exception_message
          map :mutations, to: :mutations, render_empty: :as_empty
          map :mutated_input, to: :mutated_input
        end

        def crash? = kind == CRASH
        def model_changed? = kind == MODEL_CHANGED
        def serialize_error? = kind == SERIALIZE_ERROR

        # The human line: kind, signature, and where it came from.
        #
        # @return [String]
        def to_s
          detail = exception_class ? " (#{exception_class}: #{exception_message})" : ''
          "[#{kind}] #{signature} from #{case_id} via #{mutations.join('+')}#{detail}"
        end
      end
    end
  end
end
