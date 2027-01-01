# frozen_string_literal: true

module Ceradoc
  module TreeValidation
    # Named profile validator registry for tree validation. Profiles are
    # hooks keyed by a symbol/string; Ceradoc never depends on flavor gems.
    class ProfileRegistry
      Entry = Struct.new(:key, :validator, :name, keyword_init: true)

      attr_reader :entries

      def initialize
        @entries = []
      end

      def register(key, validator = nil, name: nil, &block)
        callable = validator || block
        raise ArgumentError, 'a profile validator or block is required' unless callable

        @entries << Entry.new(
          key: key.to_s,
          validator: callable,
          name: name || validator_name(callable)
        )
        self
      end

      def fetch(key)
        wanted = key.to_s
        entries.find { |entry| entry.key == wanted }
      end

      private

      def validator_name(callable)
        case callable
        when Proc then 'block'
        when Method then callable.name.to_s
        else callable.class.name
        end
      end
    end
  end
end
