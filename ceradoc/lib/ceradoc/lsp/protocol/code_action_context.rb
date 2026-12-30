# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP CodeActionContext — the diagnostics the client is asking
      # fixes for (#764), in the lint channel's diagnostic shape. A
      # lutaml model: the JSON mapping is generated from this
      # declaration; no hand-rolled to_h, ever.
      class CodeActionContext < Lutaml::Model::Serializable
        attribute :diagnostics, Ceradoc::Lint::Channel::Lsp::Diagnostic,
                  collection: true, default: -> { [] }

        json do
          map :diagnostics, to: :diagnostics, render_empty: :as_empty
        end
      end
    end
  end
end
