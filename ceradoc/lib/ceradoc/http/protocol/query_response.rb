# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `POST /query` response (#765): the matching elements, each as
      # the one-line description `Ceradoc.describe_element` returns — the
      # `ceradoc query --output json` channel. A lutaml model: the JSON
      # mapping is generated from this declaration.
      class QueryResponse < Lutaml::Model::Serializable
        attribute :matches, :string, collection: true,
                                     default: -> { [] },
                                     required: true,
                                     desc: 'Matching element descriptions, in document order'

        json do
          map :matches, to: :matches, render_empty: :as_empty
        end
      end
    end
  end
end
