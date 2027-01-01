# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module IncludeProvenance
    # One include directive edge: file -> file, line and parse format.
    class Edge < Lutaml::Model::Serializable
      attribute :source, :string
      attribute :target, :string
      attribute :resolved_path, :string
      attribute :line, :integer
      attribute :depth, :integer
      attribute :format, :string

      def to_s
        loc = line ? "#{source}:#{line}" : source.to_s
        "#{loc} -> #{resolved_path || target}"
      end
    end
  end
end
