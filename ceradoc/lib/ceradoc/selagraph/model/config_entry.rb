# frozen_string_literal: true

module Ceradoc
  module Selagraph
    module Model
      # One entry of a named brace block. `key: value` fills +value+;
      # `key { … }` and `key:` followed by a more-indented run both fill
      # +entries+ — the corpus uses both spellings for the same nesting.
      class ConfigEntry < Base
        attribute :key, :string
        attribute :value, :string
        # True for the edition 5 map-valued field spelling `key: { … }`
        # (ceradoc-ruby#781); a group `key { … }` leaves it false. Both nest
        # their children through +entries+; the flag only keeps the map
        # spelling on the way back out.
        attribute :map_value, :boolean
        attribute :entries, ConfigEntry, collection: true
      end
    end
  end
end
