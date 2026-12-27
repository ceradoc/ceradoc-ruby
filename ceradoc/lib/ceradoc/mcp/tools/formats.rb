# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Tools
      # The `formats` tool: the capability table `ceradoc formats` prints,
      # as data.
      class Formats < Tool
        class << self
          def description
            'List the supported formats, each with its parse and serialize capabilities.'
          end

          # The capability table as wire data, one record per registered
          # format in registry order. The `version` tool reports the same
          # list.
          #
          # @return [Array<Hash>]
          def capabilities
            Ceradoc.format_capabilities.map do |name, capabilities|
              { 'name' => name.to_s,
                'parse' => capabilities[:parse],
                'serialize' => capabilities[:serialize] }
            end
          end
        end

        private

        def run(_arguments)
          JSON.pretty_generate('formats' => self.class.capabilities)
        end
      end
    end
  end
end
