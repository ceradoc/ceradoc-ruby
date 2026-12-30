# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP DocumentLink — one clickable range of a document and the
      # uri it opens (#764): an `include::`, `image::` or local
      # `link:` target. A lutaml model: the JSON mapping is generated
      # from this declaration; no hand-rolled to_h, ever.
      class DocumentLink < Lutaml::Model::Serializable
        attribute :range, Ceradoc::Lint::Channel::Lsp::PositionRange
        attribute :target, :string

        json do
          map :range, to: :range
          map :target, to: :target
        end
      end
    end
  end
end
