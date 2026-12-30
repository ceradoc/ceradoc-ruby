# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Fingerprint
    # The result of hashing files (#767): one {Entry} per file. A lutaml
    # model — the JSON mapping, loading and equality are generated from
    # the declarations.
    #
    #   report = Ceradoc::Fingerprint::Report.new(
    #     files: [Ceradoc::Fingerprint::Entry.new(
    #       path: 'manual.adoc', fingerprint: digest, format: 'asciidoc'
    #     )]
    #   )
    #   report.to_s       # => "<fingerprint>  manual.adoc"
    #   report.to_json    # => {"files":[{"path":"manual.adoc",...}]}
    class Report < Lutaml::Model::Serializable
      attribute :files, Entry, collection: true, default: -> { [] }

      # The collection is always on the wire — an empty report emits
      # {"files": []} — so every report parses back into a Report.
      json do
        map :files, to: :files, render_empty: :as_empty
      end

      # The text channel: `<fingerprint>  <path>` per file, one per line —
      # the checksum-file convention (two spaces between field and path).
      #
      # @return [String]
      def to_s
        files.map { |entry| "#{entry.fingerprint}  #{entry.path}" }.join("\n")
      end
    end
  end
end
