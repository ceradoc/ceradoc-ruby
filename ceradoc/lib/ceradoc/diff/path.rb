# frozen_string_literal: true

module Ceradoc
  module Diff
    # A structural path into a CoreModel document (#707).
    #
    # A path is `/`-separated segments `name[n]`: `name` is the spelling
    # {Ceradoc::Query} matches ({Ceradoc::Query.element_name}) and `n` is
    # the 1-based ordinal among like-named siblings. The root element's own
    # path is its name alone (`document`).
    #
    #   section[1]                   the document's first section
    #   section[1]/paragraph[2]      its second paragraph
    #   list_block[1]/list_item[3]   the third item of the first list
    #   table[1]/table_row[2]        the second row of the first table
    class Path
      Segment = ::Struct.new(:name, :index)

      # One segment per `/`-separated part: `name` or `name[n]`.
      SEGMENT_PATTERN = /\A([a-z_][a-z0-9_]*)(?:\[(\d+)\])?\z/i

      attr_reader :segments

      def initialize(segments = [])
        @segments = segments
      end

      # Extend this path with one child segment.
      #
      # @param name [String] the selector spelling of the child
      # @param index [Integer] its 1-based ordinal among like-named siblings
      # @return [Path]
      def child(name, index)
        Path.new(segments + [Segment.new(name, index)])
      end

      # @return [String] e.g. `section[1]/paragraph[2]`
      def to_s
        segments.map do |segment|
          segment.index ? "#{segment.name}[#{segment.index}]" : segment.name
        end.join('/')
      end

      class << self
        # The segment of the child at +index+ among +siblings+: the
        # selector name of the element and its 1-based ordinal among the
        # siblings that share that name.
        #
        # @param siblings [Array<CoreModel::Base>]
        # @param index [Integer]
        # @return [Array(String, Integer)]
        def segment(siblings, index)
          name = Query.element_name(siblings[index])
          ordinal = siblings[0..index].count { |sibling| Query.element_name(sibling) == name }
          [name, ordinal]
        end

        # Parse a path string.
        #
        # @param path [String]
        # @return [Array<Segment>, nil] nil when the string is not a path
        def parse(path)
          string = path.to_s
          return [] if string.empty?

          string.split('/').map do |part|
            match = SEGMENT_PATTERN.match(part)
            return nil unless match

            Segment.new(match[1], match[2]&.to_i)
          end
        end

        # Resolve a path to the element it addresses in +document+.
        #
        # @param document [CoreModel::Base]
        # @param path [String]
        # @return [CoreModel::Base, nil]
        def resolve(document, path)
          segments = parse(path)
          return nil unless segments

          segments.each_with_index.reduce(document) do |current, (segment, position)|
            return nil if current.nil?

            if position.zero? && segment.index.nil? && name_matches?(current, segment.name)
              current
            else
              descend(current, segment)
            end
          end
        end

        private

        def descend(element, segment)
          return nil if segment.index.nil? || segment.index < 1

          named = Slots.children(element).select { |child| name_matches?(child, segment.name) }
          named[segment.index - 1]
        end

        # The selector grammar does the name matching, so a path segment is
        # a selector name: exactly what `ceradoc query FILE NAME` accepts.
        def name_matches?(element, name)
          Query::Selector.parse(name).matches?(element)
        end
      end
    end
  end
end
