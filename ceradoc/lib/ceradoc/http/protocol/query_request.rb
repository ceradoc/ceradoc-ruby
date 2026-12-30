# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `POST /query` request body (#765): the document text, its
      # format and the CSS-like selector — `ceradoc query`.
      # A lutaml model: the JSON mapping is generated from this declaration.
      class QueryRequest < Lutaml::Model::Serializable
        attribute :input, :string, required: true, desc: 'Document text'
        attribute :format, :string, required: true,
                                    desc: 'Source format (asciidoc, markdown, ...)'
        attribute :selector, :string, required: true,
                                      desc: 'CSS-like selector (section, paragraph, #id, .class)'

        json do
          map :input, to: :input
          map :format, to: :format
          map :selector, to: :selector
        end
      end
    end
  end
end
