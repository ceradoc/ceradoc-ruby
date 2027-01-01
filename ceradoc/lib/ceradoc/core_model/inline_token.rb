# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module CoreModel
    # One structured inline token from {InlineContent.tokens_of} / a
    # node's +#inline_tokens+: plain text, an emphasis run (open/close
    # pair plus nested tokens), a hard or soft line break, a link/xref
    # target, a stem run, a footnote or a raw passthrough.
    class InlineToken < Lutaml::Model::Serializable
      ROLE_LEAF = 'leaf'
      ROLE_OPEN = 'open'
      ROLE_CLOSE = 'close'

      attribute :kind, :string
      attribute :role, :string, default: -> { ROLE_LEAF }
      attribute :text, :string
      attribute :source_line, :integer
      attribute :format_type, :string
      attribute :target, :string
      attribute :stem_type, :string
      attribute :constraint, :string
      attribute :depth, :integer, default: -> { 0 }

      def leaf?
        role == ROLE_LEAF
      end

      def open?
        role == ROLE_OPEN
      end

      def close?
        role == ROLE_CLOSE
      end

      def to_s
        text.to_s
      end
    end
  end
end
