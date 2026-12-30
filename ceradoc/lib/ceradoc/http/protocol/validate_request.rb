# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `POST /validate` request body (#765): the document text and
      # its format. A lutaml model: the JSON mapping is generated from
      # this declaration.
      class ValidateRequest < Lutaml::Model::Serializable
        attribute :input, :string, required: true, desc: 'Document text'
        attribute :format, :string, required: true,
                                    desc: 'Source format (asciidoc, markdown, ...)'

        json do
          map :input, to: :input
          map :format, to: :format
        end
      end
    end
  end
end
