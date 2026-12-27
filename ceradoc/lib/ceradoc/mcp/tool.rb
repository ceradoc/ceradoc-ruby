# frozen_string_literal: true

module Ceradoc
  module Mcp
    # Base class of one MCP tool (#709): a thin adapter over the library
    # call the matching CLI command makes.
    #
    # A subclass declares its wire contract as data — {Tools} lists
    # `description` and `arguments` (name -> JSON Schema property, in wire
    # order) — and implements {#run}. The base class turns the declaration
    # into the `tools/list` definition, validates the `tools/call`
    # arguments against it (every declared argument is required unless the
    # class lists it in `optional_arguments`, and each must carry its
    # declared JSON type) and returns the result as text content blocks.
    #
    # @example A tool that owns one library call
    #   class Fmt < Tool
    #     def self.description
    #       'Canonical-format document text.'
    #     end
    #
    #     def self.arguments
    #       { 'text' => { 'type' => 'string' }, 'format' => { 'type' => 'string' } }
    #     end
    #
    #     private
    #
    #     def run(arguments)
    #       Ceradoc::Formatter.format(arguments['text'], format: format_argument(arguments))
    #     end
    #   end
    class Tool
      # The JSON Schema type of every argument the built-in tools declare.
      STRING_TYPE = 'string'

      class << self
        # The tool's name on the wire: the demodulized class name in
        # snake case (Tools::Formats -> "formats").
        #
        # @return [String]
        def tool_name
          name.to_s.split('::').last.gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase
        end

        # One-line description an MCP client shows next to the tool.
        #
        # @return [String]
        def description
          raise NotImplementedError, "#{name} must declare its description"
        end

        # Argument name -> JSON Schema property, in wire order. Every
        # declared argument is required unless {optional_arguments} lists
        # it.
        #
        # @return [Hash]
        def arguments
          {}
        end

        # The declared arguments a caller may omit (or pass as null); the
        # tool decides what an omitted one means. Everything else declared
        # in {arguments} is required.
        #
        # @return [Array<String>]
        def optional_arguments
          []
        end

        # The `tools/list` entry of this tool.
        #
        # @return [Hash] name, description and inputSchema
        def definition
          {
            'name' => tool_name,
            'description' => description,
            'inputSchema' => {
              'type' => 'object',
              'properties' => arguments,
              'required' => arguments.keys - optional_arguments
            }
          }
        end
      end

      # Validate +arguments+ against the declared schema, then run.
      #
      # @param arguments [Hash] the tools/call arguments object
      # @return [String, Array<String>] the text content of the tool
      #   result — a string is one content block, an array is one block
      #   per entry
      # @raise [InvalidParams] on a missing or mistyped argument
      def call(arguments)
        self.class.arguments.each do |key, schema|
          next if arguments[key].nil? && self.class.optional_arguments.include?(key)

          raise InvalidParams, "#{self.class.tool_name}: missing required argument #{key.inspect}" unless arguments.key?(key)

          next unless schema['type'] == STRING_TYPE
          next if arguments[key].is_a?(String)

          raise InvalidParams, "#{self.class.tool_name}: argument #{key.inspect} must be a string"
        end

        run(arguments)
      end

      private

      # The tool's implementation; subclasses override.
      #
      # @param arguments [Hash] the validated tools/call arguments
      # @return [String, Array<String>] the text content of the result,
      #   one string per content block
      def run(_arguments)
        raise NotImplementedError, "#{self.class} must implement #run"
      end

      # A format argument as the registry spells it, once it is known to
      # be registered — so a typo in a format is a reported failure rather
      # than an empty lint run or a nil parse.
      #
      # @param arguments [Hash] the validated tools/call arguments
      # @param key [String] the argument holding the format
      # @return [Symbol] the normalized format
      # @raise [Ceradoc::UnsupportedFormatError] for an unregistered format
      def format_argument(arguments, key = 'format')
        format = Ceradoc.normalize_format(arguments[key])
        return format if Ceradoc.context.get_format(format)

        raise Ceradoc::UnsupportedFormatError.new(format,
                                                  available: Ceradoc.context.registered_formats)
      end
    end
  end
end
