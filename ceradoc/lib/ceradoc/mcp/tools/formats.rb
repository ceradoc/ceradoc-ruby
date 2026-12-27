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
        end

        private

        def run(_arguments)
          formats = Ceradoc.format_capabilities.map do |name, capabilities|
            { 'name' => name.to_s,
              'parse' => capabilities[:parse],
              'serialize' => capabilities[:serialize] }
          end

          JSON.pretty_generate('formats' => formats)
        end
      end
    end
  end
end
