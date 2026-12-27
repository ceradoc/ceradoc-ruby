# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Tools
      # The `version` tool: what this install is — the Ceradoc version, the
      # format capability table the `formats` tool lists, and whether the
      # native engine is loaded.
      class Version < Tool
        class << self
          def description
            'Report the Ceradoc version, the supported formats and whether the native engine is available.'
          end
        end

        private

        def run(_arguments)
          JSON.pretty_generate(
            'version' => Ceradoc::VERSION,
            'formats' => Formats.capabilities,
            'native' => Ceradoc::Native.available?
          )
        end
      end
    end
  end
end
