# frozen_string_literal: true

module Ceradoc
  module Selagraph
    # The canonical field lines of a Selagraph term.
    #
    # A term has two source spellings — the `iso-standard.term(...)`
    # constructor and the `~~~` field form — and the model carries their
    # fields in different raw shapes (constructor argument names, `def:`
    # versus `definition=`, bracketed `alt` values). The serializer and the
    # hub both use this one canonical list, so either spelling writes the
    # same field lines and re-reads to the same typed attributes.
    class TermFields
      # Field names the model maps to typed attributes, including the
      # constructor's argument spellings that map to the same attributes.
      # Every other field line (`iso.source:` in the corpus) is carried
      # through as an extra field.
      KNOWN = %w[r anchor term alt deprecated domain def definition example language source].freeze

      # Source field name -> canonical field name.
      CANONICAL_NAMES = {
        'r' => 'r', 'anchor' => 'r', 'alt' => 'alt', 'deprecated' => 'deprecated',
        'domain' => 'domain', 'def' => 'def', 'definition' => 'def',
        'example' => 'example', 'language' => 'language', 'source' => 'source'
      }.freeze

      class << self
        # @param term [Model::Term] the typed term
        # @return [Array<Array(String, String)>] field name/value pairs in
        #   the order the serializer writes them
        def of(term)
          typed = typed_values(term)
          fields = []
          seen = {}
          source_fields(term).each do |field|
            raw = field.name.to_s
            next if [BLOCK_ATTRIBUTE_KEY, 'term'].include?(raw)

            canonical = CANONICAL_NAMES[raw]
            if canonical
              next if seen[canonical]

              seen[canonical] = true
              add(fields, canonical, typed[canonical] || field.value)
            else
              add(fields, raw, field.value)
            end
          end
          typed.each do |name, value|
            next if seen[name]

            add(fields, name, value)
          end
          fields
        end

        # Field lines the model does not have a typed slot for. The reserved
        # block-attribute channel is restored as `[...]` lines, not as a
        # term field.
        def extras(term)
          fields = source_fields(term).reject do |field|
            field.name == BLOCK_ATTRIBUTE_KEY || KNOWN.include?(field.name.to_s)
          end
          fields.map { |field| [field.name, field.value] }
        end

        private

        def source_fields(term)
          return [] unless term.attribute_exist?(:fields)

          Array(term.fields)
        end

        def typed_values(term)
          {
            'r' => term.anchor,
            'alt' => Array(term.alternatives).join(', '),
            'deprecated' => term.deprecated,
            'domain' => term.domain,
            'def' => term.definition,
            'example' => term.example,
            'language' => term.language,
            'source' => term.source
          }
        end

        def add(fields, name, value)
          fields << [name, value] unless value.nil? || value.to_s.empty?
        end
      end
    end
  end
end
