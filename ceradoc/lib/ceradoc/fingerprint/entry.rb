# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Fingerprint
    # One hashed file in a {Report} (#767): its path, its semantic
    # fingerprint and the format it was parsed as. A lutaml model — the
    # JSON mapping, loading and equality are generated from the attribute
    # declarations.
    class Entry < Lutaml::Model::Serializable
      # @!attribute path
      #   @return [String] the file path as given on the command line
      attribute :path, :string

      # @!attribute fingerprint
      #   @return [String] the SHA-256 semantic fingerprint of the document
      attribute :fingerprint, :string

      # @!attribute format
      #   @return [String] the format the file was parsed as ("asciidoc",
      #     "markdown", ...)
      attribute :format, :string
    end
  end
end
