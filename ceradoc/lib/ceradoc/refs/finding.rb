# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Refs
    # One integrity finding (#762): a broken cross-reference, an
    # unresolvable include, a duplicate anchor or a missing image. A
    # lutaml model — serialization, loading and equality are generated
    # from the declarations.
    #
    # @example
    #   finding = Ceradoc::Refs::Finding.new(
    #     kind: 'unresolved_xref', source: 'doc.adoc', line: 4,
    #     target: 'missing', message: 'unresolved cross-reference: missing'
    #   )
    #   finding.unresolved_xref? # => true
    #   finding.to_s             # => 'doc.adoc:4 [unresolved_xref] ...'
    class Finding < Lutaml::Model::Serializable
      KINDS = %w[
        unresolved_xref
        unresolved_include
        duplicate_anchor
        missing_image
      ].freeze

      # @!attribute kind
      #   @return [String] one of {KINDS}
      attribute :kind, :string

      # @!attribute source
      #   @return [String] the document the finding is in
      attribute :source, :string

      # @!attribute line
      #   @return [Integer, nil] source line of the reference when known
      attribute :line, :integer

      # @!attribute target
      #   @return [String] the anchor / path the finding is about
      attribute :target, :string

      # @!attribute message
      #   @return [String] human-readable description of the finding
      attribute :message, :string

      KINDS.each do |kind|
        define_method(:"#{kind}?") { self.kind == kind }
      end

      json do
        map :kind, to: :kind
        map :source, to: :source
        map :line, to: :line, render_nil: true
        map :target, to: :target
        map :message, to: :message
      end

      # The text-channel line: `source:line [kind] message`.
      #
      # @return [String]
      def to_s
        location = line ? "#{source}:#{line}" : source.to_s
        "#{location} [#{kind}] #{message}"
      end
    end
  end
end
