# frozen_string_literal: true

module Ceradoc
  module Markdown
    module Transform
      # Depth-first collection of typed nodes from a lutaml model tree,
      # shared by the CoreModel <-> Markdown transforms.
      module Traversal
        module_function

        # @param node [Object] a model node, collection or scalar
        # @param klass [Class] the node class to collect
        # @return [Array] the matching nodes in document order
        def collect(node, klass, seen = {}.compare_by_identity, out = [])
          if node.is_a?(Array)
            node.each { |item| collect(item, klass, seen, out) }
            return out
          end
          return out unless node.is_a?(Lutaml::Model::Serializable)
          return out if seen[node]

          seen[node] = true
          out << node if node.is_a?(klass)
          node.class.attributes.each_key do |name|
            value = node.public_send(name)
            if value.is_a?(Array)
              value.each { |item| collect(item, klass, seen, out) }
            elsif value.is_a?(Lutaml::Model::Serializable)
              collect(value, klass, seen, out)
            end
          end
          out
        end
      end
    end
  end
end
