# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `POST /lint` request body (#765): the document text, its
      # format, the rule selection (`only`/`except`, the `ceradoc lint`
      # options) and optional policy layer YAML documents, later documents
      # win. A lutaml model: the JSON mapping is generated from this
      # declaration.
      class LintRequest < Lutaml::Model::Serializable
        attribute :input, :string, required: true, desc: 'Document text'
        attribute :format, :string, required: true,
                                    desc: 'Source format (asciidoc, markdown, ...)'
        attribute :only, :string, collection: true,
                                  desc: 'Run only these rule ids'
        attribute :except, :string, collection: true,
                                    desc: 'Skip these rule ids'
        attribute :policy_layers, :string, collection: true,
                                           desc: 'Policy layer YAML documents, later documents win'

        json do
          map :input, to: :input
          map :format, to: :format
          map :only, to: :only
          map :except, to: :except
          map :policy_layers, to: :policy_layers
        end
      end
    end
  end
end
