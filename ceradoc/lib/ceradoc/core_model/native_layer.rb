# frozen_string_literal: true

require 'json'

module Ceradoc
  module CoreModel
    # The CoreModel hub's native materialization layer: the wire fixups the
    # canonical model needs around the generated lutaml loader.
    #
    # Declared to Ceradoc::Native::LayerCatalog through
    # NATIVE_LAYER_REGISTRATION (see core_model.rb), so the shared
    # {Ceradoc::Native::Materializer} never names a layer's rules.
    module NativeLayer
      DEFINITION_ITEM_TYPE = 'DefinitionItem'
      # Rich-wire fields that carry a DefinitionItem's children alongside
      # the generated mapping's own collections.
      RICH_CHILDREN_FIELDS = %w[term_children definition_children].freeze
      private_constant :DEFINITION_ITEM_TYPE, :RICH_CHILDREN_FIELDS

      module_function

      # Drop the rich-wire child fields before lutaml loads: the generated
      # mappings do not declare them, and {#restore} rebuilds the children
      # from the original wire afterwards. Copy-on-write shares every
      # unchanged subtree with the input wire; only the arrays/hashes on
      # the path to a stripped field are copied.
      def normalize(value)
        strip_rich_children_fields(value)
      end

      def strip_rich_children_fields(value)
        case value
        when Array
          strip_rich_array(value)
        when Hash
          strip_rich_hash(value)
        else
          value
        end
      end

      def strip_rich_array(value)
        out = nil
        value.each_with_index do |item, index|
          stripped = strip_rich_children_fields(item)
          next if stripped.equal?(item)

          out ||= value.dup
          out[index] = stripped
        end
        out || value
      end

      def strip_rich_hash(value)
        out = nil
        value.each do |key, item|
          if RICH_CHILDREN_FIELDS.include?(key)
            out ||= value.dup
            out.delete(key)
            next
          end
          stripped = strip_rich_children_fields(item)
          next if stripped.equal?(item)

          out ||= value.dup
          out[key] = stripped
        end
        out || value
      end

      # Rebuild each DefinitionItem's children from the rich wire. A child
      # the wire wrote as a bare string stays a string, exactly as written.
      def restore(model, raw, layer)
        Ceradoc::Native::Materializer.each_model_node(model, raw) do |node, wire|
          next unless wire['type'] == DEFINITION_ITEM_TYPE && node.is_a?(DefinitionItem)

          node.term_children = rich_children(wire['term_children'], layer)
          node.definition_children = rich_children(wire['definition_children'], layer)
          prune_rich_children_from_complement(node)
        end
        model
      end

      # Keep the rich-wire fields out of the CoreModel's lutaml complement.
      # On the main Ractor the wire keeps these fields for {#restore}; lutaml
      # records unknown keys in the complement, and serialization would merge
      # them back into the JSON that the format transforms send to the engine.
      def prune_rich_children_from_complement(node)
        complement = node.complement
        return unless complement

        fields = complement.unknown_fields
        RICH_CHILDREN_FIELDS.each do |field|
          fields.delete(field) if fields.key?(field)
        end
      end

      # Encode a CoreModel for the native format serializer, carrying the
      # rich DefinitionItem definition children that CoreModel#to_json does
      # not expose as lutaml attributes. The canonical CoreModel wire is
      # unchanged; only the serializer input carries this field. Term text
      # stays on the recorded `terms` strings so the serializer's
      # delimiter escaping is unchanged (ceradoc-ruby#861).
      def serializer_wire(model)
        return model if model.is_a?(String)
        return model.to_json unless model.is_a?(Lutaml::Model::Serializable)

        raw = JSON.parse(model.to_json)
        inject_rich_definition_children(model, raw)
        JSON.generate(raw)
      end

      def inject_rich_definition_children(model, raw)
        Ceradoc::Native::Materializer.each_model_node(model, raw) do |node, wire|
          next unless node.is_a?(DefinitionItem) && wire['type'] == DEFINITION_ITEM_TYPE

          definitions = rich_wire_children(node.definition_children)
          wire['definition_children'] = definitions unless definitions.empty?
        end
      end

      def rich_wire_children(children)
        Array(children).map do |child|
          child.is_a?(String) ? child : JSON.parse(child.to_json)
        end
      end

      # ---- wire fixups ----

      def rich_children(value, layer)
        Array(value).map { |child| child.is_a?(String) ? child : layer.materialize(child) }
      end
    end
  end
end
