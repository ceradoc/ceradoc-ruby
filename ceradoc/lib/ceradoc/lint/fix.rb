# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lint
    # A mechanical correction a rule offers for one of its findings
    # (#764): the diagnostic code it addresses, the 1-based line and
    # 0-based column (UTF-16 code units, the LSP convention) with the
    # replacement length, and the replacement text. A lutaml model —
    # generated serialization, no hand-rolled to_h, ever.
    class Fix < Lutaml::Model::Serializable
      attribute :code, :string
      attribute :line, :integer
      attribute :column, :integer, default: -> { 0 }
      attribute :length, :integer, default: -> { 0 }
      attribute :replacement, :string
      attribute :title, :string

      json do
        map :code, to: :code
        map :line, to: :line
        map :column, to: :column
        map :length, to: :length
        map :replacement, to: :replacement
        map :title, to: :title
      end
    end
  end
end
