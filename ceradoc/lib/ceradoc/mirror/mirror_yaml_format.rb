# frozen_string_literal: true

require 'yaml'

module Ceradoc
  module Mirror
    # Format module for mirror YAML output.
    #
    # Registers with Ceradoc so the CLI can discover it:
    #   Ceradoc.convert(text, from: :asciidoc, to: :mirror_yaml)
    #   ceradoc convert doc.adoc -t mirror_yaml
    module MirrorYamlFormat
      class << self
        # Parse Mirror YAML text into the typed Mirror node tree.
        #
        # @param input [String] Mirror YAML source
        # @return [Ceradoc::Mirror::Node::Document]
        def parse(input, _options = {}, **)
          Ceradoc::Mirror.parse_node(input, format: :mirror_yaml)
        end

        # Read Mirror YAML text into CoreModel.
        #
        # @param input [String] Mirror YAML source
        # @return [Ceradoc::CoreModel::DocumentElement]
        # @raise [Ceradoc::Mirror::ParseError] invalid Mirror YAML
        def parse_to_core(input, _options = {}, **)
          Ceradoc::Mirror.parse_to_core(input, format: :mirror_yaml)
        end

        # Accept a Mirror node tree, transform it to CoreModel.
        def to_core(model)
          Ceradoc::Mirror.to_core(model)
        end

        # Accept CoreModel, serialize to Mirror YAML.
        def serialize(document, _options = {})
          node = Ceradoc::Mirror.transform(document)
          YAML.dump(node.to_hash)
        end

        def serialize?
          true
        end

        # Mirror YAML carries include edges as typed nodes — graph-mode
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
    module MirrorYamlFormat
      FORMAT_REGISTRATION = {
        name: :mirror_yaml,
        extensions: %w[.mirror.yaml .mirror.yml].freeze
      }.freeze
    end
  end
end
