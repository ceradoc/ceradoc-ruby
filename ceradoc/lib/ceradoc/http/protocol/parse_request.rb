# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `POST /parse` request body (#765): the document text, its
      # format, and which model to return — the canonical CoreModel hub
      # (`core`, the default) or the format's own model (`format`).
      # A lutaml model: the JSON mapping is generated from this declaration.
      class ParseRequest < Lutaml::Model::Serializable
        MODELS = %w[core format].freeze

        attribute :input, :string, required: true, desc: 'Document text'
        attribute :format, :string, required: true,
                                    desc: 'Source format (asciidoc, markdown, html, docx, ...)'
        attribute :model, :string, values: MODELS,
                                   desc: 'Model to return: core (CoreModel, the default) or format'

        json do
          map :input, to: :input
          map :format, to: :format
          map :model, to: :model
        end
      end
    end
  end
end
