# frozen_string_literal: true

module Ceradoc
  module Mcp
    # The resource catalogue of the MCP server (#766): one {Resource}
    # subclass per resource family, in wire order.
    #
    # A new resource family is a new class file, one autoload entry and
    # one registry entry — the server never changes (OCP).
    module Resources
      autoload :Formats, "#{__dir__}/resources/formats"
      autoload :Docs, "#{__dir__}/resources/docs"
      autoload :Document, "#{__dir__}/resources/document"

      # Resource class -> registry, in `resources/list` order.
      REGISTRY = [Formats, Docs, Document].freeze

      class << self
        # Every concrete resource's `resources/list` entry, in catalogue
        # order.
        #
        # @return [Array<Hash>]
        def definitions
          REGISTRY.flat_map(&:definitions)
        end

        # Every resource template's `resources/templates/list` entry, in
        # catalogue order.
        #
        # @return [Array<Hash>]
        def templates
          REGISTRY.flat_map(&:templates)
        end

        # Read one resource URI.
        #
        # @param uri [String] the requested resource URI
        # @param roots [Array<String>, nil] the directories a document
        #   read may use
        # @return [Hash] uri, mimeType and text
        # @raise [ResourceNotFound] when no resource answers +uri+
        def read(uri, roots: nil)
          resource = REGISTRY.find { |klass| klass.matches?(uri) }
          raise ResourceNotFound, "Resource not found: #{uri}" unless resource

          resource.read(uri, roots: roots)
        end
      end
    end
  end
end
