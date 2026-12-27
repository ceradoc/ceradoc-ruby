# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP TextEdit — a replacement of one range with +new_text+ (the
      # whole-document edit `textDocument/formatting` returns, #710).
      # The range is the lint channel's PositionRange model. A lutaml
      # model: the JSON mapping is generated from this declaration; no
      # hand-rolled to_h, ever.
      class TextEdit < Lutaml::Model::Serializable
        attribute :range, Ceradoc::Lint::Channel::Lsp::PositionRange
        attribute :new_text, :string

        json do
          map :range, to: :range
          map :newText, to: :new_text
        end
      end
    end
  end
end
