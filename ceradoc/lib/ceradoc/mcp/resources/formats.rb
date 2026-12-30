# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Resources
      # The `ceradoc://formats` resource (#766): the format catalogue —
      # every registered format with its extensions and `parse` /
      # `serialize` capabilities, the same table the `formats` tool and
      # `ceradoc formats` report.
      class Formats < Resource
        # The resource's only URI.
        URI_VALUE = 'ceradoc://formats'

        # The catalogue is wire JSON.
        MIME_TYPE = 'application/json'

        class << self
          def description
            'The format catalogue of this install: each format with its extensions and parse/serialize capabilities.'
          end

          def matches?(uri)
            uri == URI_VALUE
          end

          def definitions
            [{ 'uri' => URI_VALUE, 'name' => 'formats',
               'description' => description, 'mimeType' => MIME_TYPE }]
          end

          def read(_uri, **)
            { 'uri' => URI_VALUE, 'mimeType' => MIME_TYPE,
              'text' => JSON.pretty_generate('formats' => catalogue) }
          end

          # One record per registered format in registry order: name,
          # extensions and the parse/serialize capabilities.
          #
          # @return [Array<Hash>]
          def catalogue
            Ceradoc.format_capabilities.map do |name, capabilities|
              options = Ceradoc.context.registry.options_for(name) || {}
              { 'name' => name.to_s,
                'extensions' => Array(options[:extensions]).map(&:to_s),
                'parse' => capabilities[:parse],
                'serialize' => capabilities[:serialize] }
            end
          end
        end
      end
    end
  end
end
