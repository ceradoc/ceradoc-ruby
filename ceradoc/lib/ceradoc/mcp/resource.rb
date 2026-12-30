# frozen_string_literal: true

module Ceradoc
  module Mcp
    # Base class of one MCP resource (#766): data an MCP client can list
    # and read without calling a tool.
    #
    # A subclass declares which URIs it answers ({.matches?}), the
    # `resources/list` and `resources/templates/list` entries it
    # contributes ({.definitions}, {.templates}) and implements {.read},
    # which answers one URI with an MCP content entry.
    #
    # @example A resource family answering one URI
    #   class Formats < Resource
    #     def self.matches?(uri)
    #       uri == 'ceradoc://formats'
    #     end
    #
    #     def self.read(uri, roots: nil)
    #       { 'uri' => uri, 'mimeType' => 'application/json', 'text' => '{}' }
    #     end
    #   end
    class Resource
      class << self
        # One-line description an MCP client shows with the resource.
        #
        # @return [String]
        def description
          raise NotImplementedError, "#{name} must declare its description"
        end

        # Whether +uri+ addresses this resource.
        #
        # @param uri [String] the requested resource URI
        # @return [Boolean]
        def matches?(uri)
          raise NotImplementedError, "#{name} must implement .matches?"
        end

        # The concrete entries this resource contributes to
        # `resources/list`.
        #
        # @return [Array<Hash>]
        def definitions
          []
        end

        # The URI-template entries this resource contributes to
        # `resources/templates/list`.
        #
        # @return [Array<Hash>]
        def templates
          []
        end

        # Read one URI into an MCP content entry.
        #
        # @param uri [String] the requested resource URI
        # @param roots [Array<String>, nil] the directories a document
        #   read may use
        # @return [Hash] uri, mimeType and text
        # @raise [ResourceNotFound] when the resource does not exist
        def read(_uri, roots: nil)
          raise NotImplementedError, "#{name} must implement .read"
        end
      end
    end
  end
end
