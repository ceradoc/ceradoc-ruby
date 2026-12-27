# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Fidelity
    # One thing a conversion did to the document (#708): where it sits,
    # the element's CoreModel class, the source line when known, how the
    # target treated it and why. A lutaml model — the JSON mapping, loading
    # and equality are generated from the declarations.
    #
    # Treatments:
    #
    # `dropped`:: the source element is not in the re-parsed target output
    # `downgraded`:: the element came back changed (or reordered)
    # `added`:: the re-parsed target output has an element the source did
    #   not (for example generated front matter); informational, it does
    #   not make the conversion lossy
    #
    # @example
    #   loss = Ceradoc::Fidelity::Loss.new(
    #     path: 'header[1]', element_class: 'HeaderElement',
    #     source_line: 1, treatment: 'dropped',
    #     reason: 'not present in the re-parsed markdown output (was "Doc")'
    #   )
    #   loss.dropped?  # => true
    #   loss.to_s      # => '- header[1] (HeaderElement) line 1: ...'
    class Loss < Lutaml::Model::Serializable
      TREATMENTS = %w[dropped downgraded added].freeze

      # @!attribute path
      #   @return [String] structural path in the {Ceradoc::Diff} grammar
      attribute :path, :string

      # @!attribute element_class
      #   @return [String] demodulized CoreModel class name
      #     ("HeaderElement", "ParagraphBlock", ...)
      attribute :element_class, :string

      # @!attribute source_line
      #   @return [Integer, nil] the 1-based line in the source document
      #     where the element begins, when the source CoreModel knows it
      attribute :source_line, :integer

      # @!attribute treatment
      #   @return [String] one of {TREATMENTS}
      attribute :treatment, :string

      # @!attribute reason
      #   @return [String] what the conversion did, in words
      attribute :reason, :string

      TREATMENTS.each do |treatment|
        define_method(:"#{treatment}?") { self.treatment == treatment }
      end

      # The text-channel line: `- path (Class) line N: reason` with `-`
      # dropped, `~` downgraded and `+` added.
      #
      # @return [String]
      def to_s
        location = source_line ? " line #{source_line}" : ''
        "#{marker} #{path} (#{element_class})#{location}: #{reason}"
      end

      private

      def marker
        case treatment
        when 'dropped' then '-'
        when 'downgraded' then '~'
        else '+'
        end
      end
    end
  end
end
