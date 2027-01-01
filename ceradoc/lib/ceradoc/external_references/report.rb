# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module ExternalReferences
    # The result of a check/validate pass over a document set: typed
    # reference nodes plus all diagnostics (aggregated from the nodes).
    class Report < Lutaml::Model::Serializable
      include Enumerable

      attribute :references, Reference, collection: true, default: -> { [] }
      attribute :diagnostics, Diagnostic, collection: true, default: -> { [] }

      def each(&block)
        Array(references).each(&block)
      end

      def errors
        Array(diagnostics).select(&:error?)
      end

      def warnings
        Array(diagnostics).select(&:warning?)
      end

      def ok?
        errors.empty?
      end
      alias valid? ok?

      def checked?
        Array(references).all? { |ref| ref.checked? || ref.external? }
      end

      def missing
        Array(references).select(&:missing?)
      end

      def external_references
        Array(references).select(&:external?)
      end

      def invalid
        Array(references).select(&:invalid?)
      end

      def by_state(state)
        Array(references).select { |ref| ref.state == state.to_s }
      end

      def realize_all
        Array(references).each do |reference|
          ExternalReferences.realize(reference) unless reference.external?
        end
        self
      end
      alias internalize_all realize_all

      def to_s
        "#{Array(references).size} references, #{Array(diagnostics).size} diagnostics, ok=#{ok?}"
      end
    end
  end
end
