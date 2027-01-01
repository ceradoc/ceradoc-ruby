# frozen_string_literal: true

module Ceradoc
  # Tree/model validation over a CoreModel document (#2173).
  #
  # Built-in structural checks report duplicate ids, unresolved local
  # cross-references and malformed structural elements as typed
  # Diagnostics with source spans; optional registered profiles add
  # schema/flavor checks. Malformed input is reported, never raised.
  #
  #   report = document.validate(profiles: [:iso])
  #   report.diagnostics.each { |d| puts d }
  module TreeValidation
    autoload :Checker, "#{__dir__}/tree_validation/checker"
    autoload :Diagnostic, "#{__dir__}/tree_validation/diagnostic"
    autoload :ProfileRegistry, "#{__dir__}/tree_validation/profile_registry"
    autoload :Report, "#{__dir__}/tree_validation/report"

    class << self
      # Validate a CoreModel document. Returns a {Report}; never raises on
      # malformed document content.
      def validate(document, profiles: [], source: nil, source_text: nil,
                   registry: nil)
        Checker.new(profiles: profiles, source: source,
                    source_text: source_text,
                    registry: registry || self.profiles).call(document)
      end

      # Register a profile validator. The validator is called with the
      # document and returns nil, a Diagnostic, or an array of Diagnostics.
      def register_profile(name, validator = nil, &block)
        profiles.register(name, validator, &block)
      end

      def profiles
        RactorSupport.fetch(:ceradoc_tree_validation_profiles) do
          ProfileRegistry.new
        end
      end

      def reset_profiles!
        RactorSupport.store(:ceradoc_tree_validation_profiles,
                            ProfileRegistry.new)
      end
    end
  end
end
