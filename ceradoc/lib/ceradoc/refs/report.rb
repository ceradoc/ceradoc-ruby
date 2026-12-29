# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Refs
    # The result of checking a document set (#762): the ordered findings,
    # empty when the set is clean. A lutaml model — the JSON mapping,
    # loading and equality are generated from the declarations.
    #
    # @example
    #   report = Ceradoc::Refs.check('doc.adoc')
    #   report.empty?               # => true when the set is clean
    #   report.findings.each { |finding| puts finding }
    #   Ceradoc::Refs::Report.from_json(report.to_json) == report # => true
    class Report < Lutaml::Model::Serializable
      # @!attribute findings
      #   @return [Array<Finding>] one record per finding, ordered by
      #     source document, then line
      attribute :findings, Finding, collection: true, default: -> { [] }

      # The collection is always on the wire — a clean set emits
      # {"findings": []} — so every report parses back into a Report.
      json do
        map :findings, to: :findings, render_empty: :as_empty
      end

      # @return [Boolean] true when the set is clean (no findings)
      def empty?
        findings.empty?
      end
      alias clean? empty?

      # @return [Integer] the number of findings
      def size
        findings.size
      end

      # The text-channel document: findings grouped by document, one
      # block per source document. Empty when the set is clean.
      #
      # @return [String]
      def to_s
        findings.group_by(&:source).map do |source, source_findings|
          lines = source_findings.map do |finding|
            prefix = finding.line ? "#{finding.line}: " : ''
            "  #{prefix}[#{finding.kind}] #{finding.message}"
          end
          [source.to_s, *lines].join("\n")
        end.join("\n")
      end
    end
  end
end
