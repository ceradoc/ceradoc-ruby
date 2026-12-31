# frozen_string_literal: true

require 'json'

module Ceradoc
  module Mirror
    # Format module for mirror JSON output.
    #
    # Registers with Ceradoc so the CLI can discover it:
    #   Ceradoc.convert(text, from: :asciidoc, to: :mirror_json)
    #   ceradoc convert doc.adoc -t mirror_json
    module MirrorJsonFormat
      class << self
        # Parse Mirror JSON text into the typed Mirror node tree.
        #
        # @param input [String] Mirror JSON source
        # @return [Ceradoc::Mirror::Node::Document]
        def parse(input, _options = {}, **)
          Ceradoc::Mirror.parse_node(input, format: :mirror_json)
        end

        # Read Mirror JSON text into CoreModel.
        #
        # @param input [String] Mirror JSON source
        # @return [Ceradoc::CoreModel::DocumentElement]
        # @raise [Ceradoc::Mirror::ParseError] invalid Mirror JSON
        def parse_to_core(input, _options = {}, **)
          Ceradoc::Mirror.parse_to_core(input, format: :mirror_json)
        end

        # Accept a Mirror node tree, transform it to CoreModel.
        def to_core(model)
          Ceradoc::Mirror.to_core(model)
        end

        # Accept CoreModel, serialize to Mirror JSON.
        def serialize(document, options = {})
          pretty = options[:pretty] != false
          node = Ceradoc::Mirror.transform(document)
          pretty ? JSON.pretty_generate(node.to_hash) : JSON.generate(node.to_hash)
        end

        def serialize?
          true
        end

        # Mirror JSON carries include edges as typed nodes — graph-mode
        # documents round-trip losslessly.
        def preserves_unresolved_includes?
          true
        end

        def handles_model?(model)
          model.is_a?(Ceradoc::Mirror::Node)
        end
      end
    end
  end
end

# Declarative registration read by Ceradoc::Context (see FormatCatalog).
module Ceradoc
  module Mirror
    module MirrorJsonFormat
      FORMAT_REGISTRATION = {
        name: :mirror_json,
        extensions: %w[.mirror.json].freeze
      }.freeze
    end
  end
end
