# frozen_string_literal: true

module Ceradoc
  module Selagraph
    module Model
      # `include "path"` / `include "path" as name` — pull another Selagraph
      # source into the document. The node is the authored directive: file
      # resolution stays with Ceradoc's include resolver, as it does for
      # AsciiDoc.
      class Include < Base
        attribute :target, :string
        attribute :alias_name, :string
      end
    end
  end
end
