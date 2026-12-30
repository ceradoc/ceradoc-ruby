# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Http
    module Protocol
      # The `POST /validate` response (#765): whether the document is
      # valid and its errors and warnings — the `Ceradoc.validate_file`
      # result as a typed lutaml model.
      class ValidateResponse < Lutaml::Model::Serializable
        attribute :valid, :boolean, required: true,
                                    desc: 'Whether the document passed validation'
        attribute :error_count, :integer, required: true,
                                          desc: 'Number of validation errors'
        attribute :warning_count, :integer, required: true,
                                            desc: 'Number of validation warnings'
        attribute :errors, ValidationIssue, collection: true,
                                            default: -> { [] },
                                            required: true
        attribute :warnings, ValidationIssue, collection: true,
                                              default: -> { [] },
                                              required: true

        json do
          map :valid, to: :valid
          map :error_count, to: :error_count
          map :warning_count, to: :warning_count
          map :errors, to: :errors, render_empty: :as_empty
          map :warnings, to: :warnings, render_empty: :as_empty
        end
      end
    end
  end
end
