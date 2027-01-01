# frozen_string_literal: true

module Ceradoc
  module ExternalReferences
    # Pluggable validator registry keyed by media type or extension. Entries
    # preserve registration order; +for(reference)+ returns every validator
    # whose key matches the reference's media type, extension, or the
    # +any+ wildcard. The registry is deliberately hook-driven: image
    # conformance/repair (Claricle), Lutaml schema checks and similar tools
    # register themselves here without Ceradoc depending on them.
    class ValidatorRegistry
      Entry = Struct.new(:key, :validator, :name, keyword_init: true)

      class << self
        # The process-default registry with the built-in YAML and JSON
        # syntax validators registered.
        def default_registry
          registry = new
          registry.register('yaml', Validators::Yaml.new, name: 'yaml')
          registry.register('json', Validators::Json.new, name: 'json')
          registry
        end
      end

      attr_reader :entries

      def initialize
        @entries = []
      end

      # Register a validator. +key+ may be a media type ('image/svg+xml'),
      # an extension ('svg', '.svg'), or :any. +validator+ may be any
      # callable responding to #call(reference); a block is accepted too.
      def register(key, validator = nil, name: nil, &block)
        callable = validator || block
        raise ArgumentError, 'a validator or block is required' unless callable

        entry = Entry.new(
          key: normalize_key(key),
          validator: callable,
          name: name || validator_name(callable)
        )
        @entries << entry
        self
      end

      # All validators matching this reference, in registration order.
      def for(reference)
        keys = keys_for(reference)
        entries.select { |entry| entry.key == 'any' || keys.include?(entry.key) }
      end

      def empty?
        entries.empty?
      end

      private

      def keys_for(reference)
        keys = []
        media = reference.media_type.to_s.split(';', 2).first.to_s.strip.downcase
        keys << normalize_key(media) unless media.empty?
        %i[target resolved_path].each do |field|
          path = reference.public_send(field).to_s
          ext = File.extname(path.split(/[?#]/, 2).first.to_s).delete_prefix('.').downcase
          keys << normalize_key(ext) unless ext.empty?
        end
        keys.uniq
      end

      def normalize_key(key)
        key.to_s.strip.downcase.delete_prefix('.')
      end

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
