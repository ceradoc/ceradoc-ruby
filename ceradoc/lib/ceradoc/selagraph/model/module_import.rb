# frozen_string_literal: true

module Ceradoc
  module Selagraph
    module Model
      # `use iso-standard` — the document declares a semantic vocabulary it
      # consumes. This is Selagraph's module import: an explicit, named
      # dependency rather than a hardcoded dialect. `use ceramics from
      # "models/ceramics.lml"` names the LML model schema the module's
      # vocabulary is imported from (edition 4, Model schema import).
      class ModuleImport < Base
        attribute :name, :string
        # The schema path of a `from` clause; nil for a bare `use`.
        attribute :from, :string
      end
    end
  end
end
