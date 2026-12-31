# frozen_string_literal: true

require 'date'
require 'json'
require 'lutaml/model'
require 'yaml'

module Ceradoc
  module Mirror
    # Reads Mirror JSON/YAML text into the typed Mirror node tree.
    #
    # This is the input side of the Mirror lane: decode the serialized
    # wire shape, materialize the existing {Node} and {Mark} models
    # through {Mirror.from_hash}, and hand the tree to
    # {MirrorToCoreModel} for the CoreModel transform. Every failure is
    # reported as a {ParseError} with the source, position and the
    # offending type/value where the input supplies one, matching the
    # error contract of the other text formats.
    class Parser
      FORMATS = {
        mirror_json: :json,
        json: :json,
        mirror_yaml: :yaml,
        yaml: :yaml
      }.freeze

      AVAILABLE_FORMATS = %i[mirror_json mirror_yaml].freeze
      PERMITTED_YAML_CLASSES = [Date, Time, DateTime].freeze

      attr_reader :format

      def initialize(format: :mirror_json)
        @format = normalize_format(format)
        @kind = FORMATS.fetch(@format)
      end

      # Decode Mirror text into a Mirror document node.
      #
      # @param text [String] Mirror JSON or YAML text
      # @return [Node::Document]
      # @raise [ParseError] malformed serialization, unknown node type,
      #   or a root that is not a document
      def parse(text)
        source = text.to_s
        data = decode(source)
        node = build_node(data, source)
        validate_root!(node, source)
        node
      end

      # Decode Mirror text and transform it to CoreModel.
      #
      # @param text [String] Mirror JSON or YAML text
      # @return [CoreModel::DocumentElement]
      # @raise [ParseError]
      def parse_to_core(text)
        MirrorToCoreModel.new.call(parse(text))
      rescue ParseError
        raise
      rescue Mirror::Error => e
        raise structure_error(e, text.to_s)
      rescue NoMethodError, ArgumentError, TypeError, KeyError,
             Lutaml::Model::Error => e
        raise ParseError.new(e.message, source: text.to_s, format: format)
      end

      private

      def normalize_format(format)
        name = format.to_sym
        return name if FORMATS.key?(name)

        raise Ceradoc::UnsupportedFormatError.new(
          format, available: AVAILABLE_FORMATS
        )
      end

      def decode(source)
        @kind == :json ? decode_json(source) : decode_yaml(source)
      end

      def decode_json(source)
        JSON.parse(source)
      rescue JSON::ParserError => e
        line, column = json_position(e.message)
        raise ParseError.new(strip_position(e.message), source: source,
                                                        line: line,
                                                        column: column,
                                                        format: format)
      end

      def decode_yaml(source)
        YAML.safe_load(source, permitted_classes: PERMITTED_YAML_CLASSES,
                               aliases: false)
      rescue Psych::Exception => e
        line = e.is_a?(Psych::SyntaxError) ? e.line : nil
        column = e.is_a?(Psych::SyntaxError) ? e.column : nil
        raise ParseError.new(strip_position(e.message), source: source,
                                                        line: line,
                                                        column: column,
                                                        format: format)
      end

      # JSON::ParserError and Psych::SyntaxError embed their position in
      # the message on the Ruby versions this gem supports; the parse lane
      # reports it through ParseError's structured line/column instead.
      def json_position(message)
        match = /at line (\d+) column (\d+)/.match(message)
        match ? [match[1].to_i, match[2].to_i] : [nil, nil]
      end

      def strip_position(message)
        message.to_s.sub(/\s+at line \d+ column \d+\z/, '')
      end

      def build_node(data, source)
        unless data.is_a?(Hash)
          raise ParseError.new(
            "Mirror document must be a JSON object or YAML mapping, got #{data.class}",
            source: source, format: format,
            line: source.empty? ? nil : 1, column: source.empty? ? nil : 1
          )
        end

        Mirror.from_hash(data)
      rescue UnknownNodeTypeError => e
        raise ParseError.new(e.message, source: source,
                                        line: line_for_type(source, e.type),
                                        column: column_for_type(source, e.type),
                                        format: format)
      rescue Mirror::Error, Lutaml::Model::Error,
             ArgumentError, TypeError, NoMethodError, KeyError => e
        raise ParseError.new(e.message, source: source, format: format)
      end

      def validate_root!(node, source)
        return if node.is_a?(Node::Document)

        type = node.type
        raise ParseError.new(
          "Mirror document root must have type 'doc', got #{type.inspect}",
          source: source, format: format,
          line: line_for_type(source, type),
          column: column_for_type(source, type)
        )
      end

      def structure_error(error, source)
        type = error.is_a?(UnknownNodeTypeError) ? error.type : nil
        ParseError.new(error.message, source: source, format: format,
                                      line: line_for_type(source, type),
                                      column: column_for_type(source, type))
      end

      def line_for_type(source, type)
        return nil if type.nil?

        index = type_offset(source, type)
        index && (source[0...index].count("\n") + 1)
      end

      def column_for_type(source, type)
        return nil if type.nil?

        index = type_offset(source, type)
        return nil unless index

        last_newline = source[0...index].rindex("\n")
        last_newline ? index - last_newline : index + 1
      end

      def type_offset(source, type)
        return nil if source.empty?

        token = type.to_s
        pattern = if @kind == :json
                    /"type"\s*:\s*"#{Regexp.escape(token)}"/
                  else
                    /^[ \t-]*type:\s*["']?#{Regexp.escape(token)}["']?[ \t]*$/
                  end
        match = pattern.match(source)
        return nil unless match

        quoted_start = match.begin(0)
        source.index(token, quoted_start)
      end
    end
  end
end
