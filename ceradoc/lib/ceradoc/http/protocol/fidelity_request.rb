# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `POST /fidelity` request body (#765): the document text, its
      # source format and the target format — the `ceradoc convert
      # --report` fidelity report.
      # A lutaml model: the JSON mapping is generated from this declaration.
      class FidelityRequest < Lutaml::Model::Serializable
        attribute :input, :string, required: true, desc: 'Source document text'
        attribute :from, :string, required: true,
                                  desc: 'Source format (asciidoc, markdown, html, docx, ...)'
        attribute :to, :string, required: true,
                                desc: 'Target format (markdown, asciidoc, html, ...)'

        json do
          map :input, to: :input
          map :from, to: :from
          map :to, to: :to
        end
      end
    end
  end
end
