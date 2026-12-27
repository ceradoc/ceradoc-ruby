# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Fidelity
    # The counts of a {Report}'s losses, one per {Loss::TREATMENTS}
    # treatment plus the total. A lutaml model — the JSON mapping, loading
    # and equality are generated from the declarations.
    #
    # @example
    #   summary = Ceradoc::Fidelity::Summary.count(report.losses)
    #   summary.dropped  # => 1
    #   summary.total    # => 2
    class Summary < Lutaml::Model::Serializable
      # @!attribute dropped
      #   @return [Integer] losses the target output lacks
      attribute :dropped, :integer, default: -> { 0 }

      # @!attribute downgraded
      #   @return [Integer] losses the target output changed or reordered
      attribute :downgraded, :integer, default: -> { 0 }

      # @!attribute added
      #   @return [Integer] elements only the target output has
      attribute :added, :integer, default: -> { 0 }

      # @!attribute total
      #   @return [Integer] all losses
      attribute :total, :integer, default: -> { 0 }

      class << self
        # Count a loss collection by treatment.
        #
        # @param losses [Array<Ceradoc::Fidelity::Loss>]
        # @return [Summary]
        def count(losses)
          treatments = losses.map(&:treatment)
          new(dropped: treatments.count('dropped'),
              downgraded: treatments.count('downgraded'),
              added: treatments.count('added'),
              total: losses.size)
        end
      end

      # @return [String] e.g. `1 dropped, 0 downgraded, 2 added`
      def to_s
        "#{dropped} dropped, #{downgraded} downgraded, #{added} added"
      end
    end
  end
end
