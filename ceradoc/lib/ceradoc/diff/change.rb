# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Diff
    # One difference between two documents (#707): where it sits, what
    # happened, the element's CoreModel class and the before/after
    # summaries (text where the element has text). A lutaml model — the
    # JSON mapping, loading and equality are generated from the
    # declarations; nothing is hand-rolled.
    #
    # @example
    #   change = Ceradoc::Diff::Change.new(
    #     path: 'section[1]/paragraph[2]', kind: 'changed',
    #     element_class: 'ParagraphBlock', before: 'old', after: 'new'
    #   )
    #   change.changed?  # => true
    #   change.to_s      # => '~ section[1]/paragraph[2]: "old" → "new"'
    class Change < Lutaml::Model::Serializable
      KINDS = %w[added removed changed moved].freeze

      # @!attribute path
      #   @return [String] structural path, in the new document for
      #     added/changed/moved, in the old document for removed
      attribute :path, :string

      # @!attribute kind
      #   @return [String] one of {KINDS}
      attribute :kind, :string

      # @!attribute element_class
      #   @return [String] demodulized CoreModel class name
      #     ("ParagraphBlock", "TableRow", ...)
      attribute :element_class, :string

      # @!attribute before
      #   @return [String, nil] the old element's summary (nil for added)
      attribute :before, :string

      # @!attribute after
      #   @return [String, nil] the new element's summary (nil for removed)
      attribute :after, :string

      # @!attribute from_path
      #   @return [String, nil] the old path of a moved element
      attribute :from_path, :string

      KINDS.each do |kind|
        define_method(:"#{kind}?") { self.kind == kind }
      end

      # The text-channel line: `~ path: "old" → "new"`, `+ path (Class) "text"`,
      # `- path (Class) "text"`, `> path (Class) "text" (from old/path)`.
      # A `changed` element whose text is identical on both sides (its other
      # attributes moved) names its class instead of repeating the text.
      #
      # @return [String]
      def to_s
        case kind
        when 'added' then "+ #{path} (#{element_class}) #{quoted(after)}"
        when 'removed' then "- #{path} (#{element_class}) #{quoted(before)}"
        when 'moved' then "> #{path} (#{element_class}) #{quoted(after)} (from #{from_path})"
        else changed_line
        end
      end

      private

      def changed_line
        return "~ #{path} (#{element_class}): attributes differ" if before == after

        "~ #{path}: #{quoted(before)} → #{quoted(after)}"
      end

      def quoted(text)
        text.nil? ? '' : "\"#{text}\""
      end
    end
  end
end
