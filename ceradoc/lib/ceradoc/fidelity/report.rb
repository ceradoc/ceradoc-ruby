# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Fidelity
    # The fidelity report of a conversion (#708): what the target format
    # kept, dropped, downgraded or added. A lutaml model — the JSON
    # mapping, loading and equality are generated from the declarations.
    #
    # `lossless` is true only when nothing was dropped or downgraded;
    # `added` losses are reported but do not make the conversion lossy.
    # When the target output could not be re-parsed, `lossless` is nil
    # (unknown) and `note` says why — the report never guesses.
    #
    # @example
    #   report = Ceradoc::Fidelity.report(adoc_text, from: :asciidoc, to: :markdown)
    #   report.lossless?                                   # => false
    #   report.losses.each { |loss| puts loss }
    #   report.summary.dropped                             # => 1
    #   Ceradoc::Fidelity::Report.from_json(report.to_json) == report # => true
    class Report < Lutaml::Model::Serializable
      # @!attribute source_format
      #   @return [String] the conversion's source format
      attribute :source_format, :string

      # @!attribute target_format
      #   @return [String] the conversion's target format
      attribute :target_format, :string

      # @!attribute lossless
      #   @return [Boolean, nil] true when nothing was dropped or
      #     downgraded, false when a loss exists, nil when the target
      #     output could not be re-parsed (see +note+)
      attribute :lossless, :boolean

      # @!attribute losses
      #   @return [Array<Loss>] every loss of the conversion, in
      #     document order
      attribute :losses, Loss, collection: true, default: -> { [] }

      # @!attribute note
      #   @return [String, nil] why losslessness is unknown; nil when the
      #     conversion was verified
      attribute :note, :string

      # @!attribute summary
      #   @return [Summary] loss counts by treatment
      attribute :summary, Summary, default: -> { Summary.count(losses) }

      json do
        map :source_format, to: :source_format
        map :target_format, to: :target_format
        map :lossless, to: :lossless, render_nil: true
        map :losses, to: :losses, render_empty: :as_empty
        map :note, to: :note
        map :summary, to: :summary, render_default: true
      end

      class << self
        # Whether a loss collection is lossless: no dropped or downgraded
        # entry. `added` entries are informational and do not make a
        # conversion lossy.
        #
        # @param losses [Array<Loss>]
        # @return [Boolean]
        def lossless_for(losses)
          losses.none? { |loss| loss.dropped? || loss.downgraded? }
        end
      end

      # @return [Boolean] true only when the conversion was verified
      #   lossless
      def lossless?
        lossless == true
      end

      # @return [Boolean] true when the target output could not be
      #   re-parsed, so losslessness is unknown
      def unknown?
        lossless.nil?
      end

      # @return [Boolean] true when a construct was dropped or downgraded
      def lossy?
        losses.any? { |loss| loss.dropped? || loss.downgraded? }
      end

      # @return [Array<Loss>] the losses the target output lacks
      def dropped
        losses.select(&:dropped?)
      end

      # @return [Array<Loss>] the losses the target output changed
      def downgraded
        losses.select(&:downgraded?)
      end

      # @return [Array<Loss>] the elements only the target output has
      def added
        losses.select(&:added?)
      end

      # The text-channel document: a headline, then one line per loss.
      #
      # @return [String]
      def to_s
        [headline, *losses.map(&:to_s)].join("\n")
      end

      private

      def headline
        prefix = "fidelity: #{source_format} -> #{target_format}: "
        if unknown?
          "#{prefix}unknown (#{note})"
        elsif lossless?
          "#{prefix}lossless"
        else
          "#{prefix}not lossless (#{summary})"
        end
      end
    end
  end
end
