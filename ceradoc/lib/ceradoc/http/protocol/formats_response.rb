# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `GET /formats` response (#765): every registered format with
      # its parse and serialize capabilities. A lutaml model: the JSON
      # mapping is generated from this declaration.
      class FormatsResponse < Lutaml::Model::Serializable
        attribute :formats, FormatCapability, collection: true,
                                              default: -> { [] },
                                              required: true

        json do
          map :formats, to: :formats, render_empty: :as_empty
        end
      end
    end
  end
end
