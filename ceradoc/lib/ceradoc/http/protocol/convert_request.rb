# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `POST /convert` request body (#765): the source document text,
      # its format, the target format and the serialization options the
      # `ceradoc convert` command exposes. A lutaml model: the option
      # definitions below are the same ones the request validator and the
      # OpenAPI 3.1 description read.
      class ConvertRequest < Lutaml::Model::Serializable
        attribute :input, :string, required: true,
                                   desc: 'Source document text'
        attribute :from, :string, required: true,
                                  desc: 'Source format (asciidoc, markdown, html, docx, ...)'
        attribute :to, :string, required: true,
                                desc: 'Target format (markdown, asciidoc, html, ...)'
        attribute :toc, :boolean,
                  desc: 'Include a table of contents'
        attribute :toc_levels, :integer,
                  desc: 'TOC depth (1-5)'
        attribute :section_numbers, :boolean,
                  desc: 'Enable section numbering'
        attribute :section_number_levels, :integer,
                  desc: 'Section numbering depth (1-6)'
        attribute :lang, :string,
                  desc: 'Document language code'
        attribute :theme, :string, values: %w[classic modern],
                                   desc: 'HTML theme'
        attribute :asset_delivery, :string, values: %w[embedded external],
                                            desc: 'Asset delivery mode'
        attribute :allow_unresolved_includes, :boolean,
                  desc: 'Allow serialization with unresolved includes'

        json do
          map :input, to: :input
          map :from, to: :from
          map :to, to: :to
          map :toc, to: :toc
          map :toc_levels, to: :toc_levels
          map :section_numbers, to: :section_numbers
          map :section_number_levels, to: :section_number_levels
          map :lang, to: :lang
          map :theme, to: :theme
          map :asset_delivery, to: :asset_delivery
          map :allow_unresolved_includes, to: :allow_unresolved_includes
        end
      end
    end
  end
end
