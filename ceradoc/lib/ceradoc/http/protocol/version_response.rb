# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `GET /version` response (#765): the Ceradoc version, the
      # format capability table and whether the native engine is loaded.
      # A lutaml model: the JSON mapping is generated from this declaration.
      class VersionResponse < Lutaml::Model::Serializable
        attribute :version, :string, required: true, desc: 'Ceradoc version'
        attribute :formats, FormatCapability, collection: true,
                                              default: -> { [] },
                                              required: true,
                                              desc: 'Supported formats with their capabilities'
        attribute :native, :boolean, required: true,
                                     desc: 'Whether the native engine is available'

        json do
          map :version, to: :version
          map :formats, to: :formats, render_empty: :as_empty
          map :native, to: :native
        end
      end
    end
  end
end
