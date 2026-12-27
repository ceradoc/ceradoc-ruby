# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module Lsp
    module Protocol
      # LSP VersionedTextDocumentIdentifier — the document a
      # `didChange` is about, with the version the change creates
      # (#710). A lutaml model: the JSON mapping is generated from this
      # declaration; no hand-rolled to_h, ever.
      class VersionedTextDocumentIdentifier < Lutaml::Model::Serializable
        attribute :uri, :string
        attribute :version, :integer

        json do
          map :uri, to: :uri
          map :version, to: :version
        end
      end
    end
  end
end
