# frozen_string_literal: true

module Ceradoc
  module Selagraph
    # A document fill-in instance materialized through an imported LML
    # model's mappings during {Selagraph.evaluate} (ceradoc-ruby#635): the
    # type it fills, the imported class, the filled instance (the engine's
    # JSON wire) and the text written through the model's own mapping for
    # +format+.
    class Materialization
      attr_reader :path, :type_name, :class_name, :instance, :format, :text

      def initialize(path:, type_name:, class_name:, instance:, format:, text:)
        @path = path.to_s.freeze
        @type_name = type_name.to_s.freeze
        @class_name = class_name.to_s.freeze
        @instance = instance.freeze
        @format = format.to_s.freeze
        @text = text.to_s.freeze
        freeze
      end
    end
  end
end
