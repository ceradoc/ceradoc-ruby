# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # One validation error or warning of a `POST /validate` response
      # (#765): the message and, when known, the document path and code.
      # A lutaml model: the JSON mapping is generated from this declaration.
      class ValidationIssue < Lutaml::Model::Serializable
        attribute :message, :string, required: true, desc: 'What failed validation'
        attribute :path, :string, desc: 'Document path of the issue, when known'
        attribute :code, :string, desc: 'Issue code, when known'

        json do
          map :message, to: :message
          map :path, to: :path
          map :code, to: :code
        end
      end
    end
  end
end
