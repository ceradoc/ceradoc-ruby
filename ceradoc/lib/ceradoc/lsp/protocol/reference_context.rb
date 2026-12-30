# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP ReferenceContext — whether `textDocument/references` also
      # reports the anchor declaration itself (#764). A lutaml model:
      # the JSON mapping is generated from this declaration; no
      # hand-rolled to_h, ever.
      class ReferenceContext < Lutaml::Model::Serializable
        attribute :include_declaration, :boolean

        json do
          map :includeDeclaration, to: :include_declaration
        end
      end
    end
  end
end
