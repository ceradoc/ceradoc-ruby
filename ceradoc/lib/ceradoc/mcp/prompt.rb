# frozen_string_literal: true

module Ceradoc
  module Mcp
    # Base class of one MCP prompt (#766): a reusable workflow template an
    # MCP client offers the user.
    #
    # A subclass declares its wire contract as data — {.description} and
    # {.arguments} (name -> JSON Schema property, in wire order) — and
    # implements {#run}. The base class turns the declaration into the
    # `prompts/list` definition, validates the `prompts/get` arguments
    # against it (every declared argument is required unless the class
    # lists it in {.optional_arguments}, and each must carry its declared
    # JSON type) and wraps the rendered text in the prompt result.
    #
    # @example A prompt that renders one user message
    #   class LintAndFix < Prompt
    #     def self.description
    #       'Lint a document and fix the reported issues.'
    #     end
    #
    #     def self.arguments
    #       { 'document' => { 'type' => 'string', 'description' => 'The document text' } }
    #     end
    #
    #     private
    #
    #     def run(arguments)
    #       message("Lint the following document:\n\n#{arguments['document']}")
    #     end
    #   end
    class Prompt
      # The JSON Schema type of every argument the built-in prompts declare.
      STRING_TYPE = 'string'

      class << self
        # The prompt's name on the wire: the demodulized class name in
        # kebab case (Prompts::ConvertDocument -> "convert-document").
        #
        # @return [String]
        def prompt_name
          name.to_s.split('::').last.gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase.tr('_', '-')
        end

        # One-line description an MCP client shows next to the prompt.
        #
        # @return [String]
        def description
          raise NotImplementedError, "#{name} must declare its description"
        end

        # Argument name -> JSON Schema property, in wire order. Every
        # declared argument is required unless {.optional_arguments} lists
        # it.
        #
        # @return [Hash]
        def arguments
          {}
        end

        # The declared arguments a caller may omit; the prompt decides
        # what an omitted one means. Everything else is required.
        #
        # @return [Array<String>]
        def optional_arguments
          []
        end

        # The `prompts/list` entry of this prompt.
        #
        # @return [Hash] name, description and arguments
        def definition
          {
            'name' => prompt_name,
            'description' => description,
            'arguments' => arguments.map do |argument_name, schema|
              { 'name' => argument_name,
                'description' => schema['description'],
                'required' => !optional_arguments.include?(argument_name) }
            end
          }
        end
      end

      # Validate +arguments+ against the declared schema, then run.
      #
      # @param arguments [Hash] the prompts/get arguments object
      # @return [Hash] the prompts/get result: description and messages
      # @raise [InvalidParams] on a missing or mistyped argument
      def call(arguments)
        self.class.arguments.each do |key, schema|
          next if arguments[key].nil? && self.class.optional_arguments.include?(key)

          raise InvalidParams, "#{self.class.prompt_name}: missing required argument #{key.inspect}" unless arguments.key?(key)

          next unless schema['type'] == STRING_TYPE
          next if arguments[key].is_a?(String)

          raise InvalidParams, "#{self.class.prompt_name}: argument #{key.inspect} must be a string"
        end

        run(arguments)
      end

      private

      # The prompt's implementation; subclasses override.
      #
      # @param arguments [Hash] the validated prompts/get arguments
      # @return [Hash] the prompts/get result
      def run(_arguments)
        raise NotImplementedError, "#{self.class} must implement #run"
      end

      # The prompts/get result carrying +text+ as the one user message.
      #
      # @param text [String] the rendered prompt text
      # @return [Hash]
      def message(text)
        {
          'description' => self.class.description,
          'messages' => [
            { 'role' => 'user', 'content' => { 'type' => 'text', 'text' => text } }
          ]
        }
      end
    end
  end
end
