# frozen_string_literal: true

module Ceradoc
  # Include provenance edges: one directed edge from the including file
  # (or document base directory when the host path is unknown) to each
  # resolved include target, with the directive's source line and depth.
  # Emitted into a caller-owned array by +resolve_includes(...,
  # provenance: [])+.
  module IncludeProvenance
    autoload :Edge, "#{__dir__}/include_provenance/edge"
  end
end
