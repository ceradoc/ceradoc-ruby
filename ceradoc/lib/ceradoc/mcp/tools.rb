# frozen_string_literal: true

module Ceradoc
  module Mcp
    # The tool catalogue of the MCP server (#709): one {Tool} subclass
    # per library capability, in wire order.
    #
    # A new tool is a new class file, one autoload entry and one registry
    # entry — the server and the CLI never change (OCP).
    module Tools
      autoload :Convert, "#{__dir__}/tools/convert"
      autoload :Parse, "#{__dir__}/tools/parse"
      autoload :Lint, "#{__dir__}/tools/lint"
      autoload :Fmt, "#{__dir__}/tools/fmt"
      autoload :Validate, "#{__dir__}/tools/validate"
      autoload :Query, "#{__dir__}/tools/query"
      autoload :Info, "#{__dir__}/tools/info"
      autoload :Formats, "#{__dir__}/tools/formats"
      autoload :Diff, "#{__dir__}/tools/diff"
      autoload :Fidelity, "#{__dir__}/tools/fidelity"
      autoload :Version, "#{__dir__}/tools/version"

      # Tool name on the wire -> tool class, in the order `tools/list`
      # reports them.
      REGISTRY = {
        'convert' => Convert,
        'parse' => Parse,
        'lint' => Lint,
        'fmt' => Fmt,
        'validate' => Validate,
        'query' => Query,
        'info' => Info,
        'formats' => Formats,
        'diff' => Diff,
        'fidelity' => Fidelity,
        'version' => Version
      }.freeze

      class << self
        # Every tool's `tools/list` definition, in catalogue order.
        #
        # @return [Array<Hash>]
        def definitions
          REGISTRY.values.map(&:definition)
        end

        # The tool class registered under +name+.
        #
        # @param name [String] the wire name
        # @return [Class, nil] the Tool subclass, nil for an unknown name
        def find(name)
          REGISTRY[name.to_s]
        end
      end
    end
  end
end
