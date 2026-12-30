# frozen_string_literal: true

module Ceradoc
  module Http
    # The request-model reader (#765): turns a lutaml model's attribute
    # declarations into the JSON Schema an OpenAPI 3.1 description embeds
    # ({json_schema}) and validates an incoming JSON object against those
    # same declarations before it is loaded into the model ({validate!}).
    #
    # One declaration drives both, so the contract the server enforces and
    # the contract it publishes at /openapi.json cannot drift apart.
    module Schema
      module_function

      # The JSON Schema object for +model_class+.
      #
      # @param model_class [Class] a Lutaml::Model::Serializable subclass
      # @return [Hash] JSON Schema 2020-12 object schema
      def json_schema(model_class)
        properties = {}
        required = []

        model_class.attributes.each do |name, attribute|
          properties[name.to_s] = property_schema(attribute)
          required << name.to_s if attribute.options[:required]
        end

        schema = { 'type' => 'object', 'properties' => properties }
        schema['required'] = required unless required.empty?
        schema
      end

      # Validate a decoded JSON object against +model_class+'s declared
      # attributes: unknown fields, missing required fields, wrong JSON
      # types and enum violations are all {BadRequest}.
      #
      # @param body [Object] the JSON.parse result
      # @param model_class [Class] a Lutaml::Model::Serializable subclass
      # @return [void]
      # @raise [Ceradoc::Http::BadRequest] when the body does not match
      def validate!(body, model_class)
        raise BadRequest, 'request body must be a JSON object' unless body.is_a?(Hash)

        attributes = model_class.attributes
        reject_unknown_fields!(body, attributes)
        attributes.each do |name, attribute|
          value = body[name.to_s]
          if value.nil?
            raise BadRequest, "missing required field: #{name}" if attribute.options[:required]

            next
          end

          validate_field!(name, value, attribute)
        end
      end

      # Reject a body carrying a field no attribute declares.
      def reject_unknown_fields!(body, attributes)
        unknown = body.keys - attributes.keys.map(&:to_s)
        raise BadRequest, "unknown field: #{unknown.first}" unless unknown.empty?
      end

      # One declared attribute's value: required, type, items and enum.
      def validate_field!(name, value, attribute)
        if attribute.collection?
          validate_collection!(name, value, attribute)
        else
          validate_scalar!(name, value, attribute)
        end
        validate_enum!(name, value, attribute)
      end

      def validate_collection!(name, value, attribute)
        raise BadRequest, "field #{name.to_s.inspect} must be an array" unless value.is_a?(Array)

        value.each do |item|
          validate_scalar!("#{name}[]", item, attribute)
        end
      end

      def validate_scalar!(name, value, attribute)
        return if matches_type?(value, attribute.type)

        raise BadRequest,
              "field #{name.to_s.inspect} must be #{type_description(attribute.type)}"
      end

      def validate_enum!(name, value, attribute)
        values = attribute.options[:values]
        return if values.nil?
        return if Array(value).all? { |item| values.include?(item) }

        raise BadRequest,
              "field #{name.to_s.inspect} must be one of: #{values.join(', ')}"
      end

      def matches_type?(value, type)
        return value.is_a?(String) if type == Lutaml::Model::Type::String
        return [true, false].include?(value) if type == Lutaml::Model::Type::Boolean
        return value.is_a?(Integer) if type == Lutaml::Model::Type::Integer
        return value.is_a?(Numeric) if type == Lutaml::Model::Type::Float
        return value.is_a?(Hash) if model_type?(type)

        false
      end

      def model_type?(type)
        type.is_a?(Class) && type <= Lutaml::Model::Serializable
      end

      def type_description(type)
        return 'a string' if type == Lutaml::Model::Type::String
        return 'a boolean' if type == Lutaml::Model::Type::Boolean
        return 'an integer' if type == Lutaml::Model::Type::Integer
        return 'a number' if type == Lutaml::Model::Type::Float
        return 'an object' if model_type?(type)

        'the declared type'
      end

      # The JSON Schema property of one declared attribute.
      def property_schema(attribute)
        schema = type_schema(attribute.type)
        schema = { 'type' => 'array', 'items' => schema } if attribute.collection?
        schema = schema.merge('enum' => attribute.options[:values]) if attribute.options[:values]
        schema = schema.merge('description' => attribute.options[:desc]) if attribute.options[:desc]
        schema
      end

      def type_schema(type)
        json_type = json_type(type)
        return { 'type' => json_type } if json_type

        return json_schema(type) if model_type?(type)

        {}
      end

      def json_type(type)
        return 'string' if type == Lutaml::Model::Type::String
        return 'boolean' if type == Lutaml::Model::Type::Boolean
        return 'integer' if type == Lutaml::Model::Type::Integer
        return 'number' if type == Lutaml::Model::Type::Float

        nil
      end
    end
  end
end
