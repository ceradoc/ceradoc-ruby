# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module TreeValidation
    # Outcome of a tree validation pass: typed diagnostics plus convenience
    # views.
    class Report < Lutaml::Model::Serializable
      include Enumerable

      attribute :diagnostics, Diagnostic, collection: true, default: -> { [] }

      def each(&block)
        Array(diagnostics).each(&block)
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

      def empty?
        Array(diagnostics).empty?
      end

      def to_s
        return 'valid' if ok? && Array(diagnostics).empty?

        Array(diagnostics).map(&:to_s).join("\n")
      end
    end
  end
end
