# frozen_string_literal: true

require 'base64'
require 'lutaml/model'

module Ceradoc
  module ExternalReferences
    # A typed external-reference node: one reference occurrence in a source
    # document with its source span, resolution, media type and lifecycle
    # state. States: +unchecked+ (not checked / missing), +checked+
    # (exists and readable), +validated+ (validators passed), +invalid+
    # (validators reported errors).
    class Reference < Lutaml::Model::Serializable
      STATE_UNCHECKED = 'unchecked'
      STATE_CHECKED = 'checked'
      STATE_VALIDATED = 'validated'
      STATE_INVALID = 'invalid'
      STATE_MISSING = 'missing'

      attribute :kind, :string
      attribute :target, :string
      attribute :source, :string
      attribute :line, :integer
      attribute :column, :integer
      attribute :element_id, :string
      attribute :element_path, :string
      attribute :resolved_path, :string
      attribute :uri, :string
      attribute :media_type, :string
      attribute :resolution_error, :string
      attribute :state, :string, default: -> { STATE_UNCHECKED }
      attribute :checked, :boolean, default: -> { false }
      attribute :validated, :boolean, default: -> { false }
      attribute :repaired, :boolean, default: -> { false }
      attribute :external, :boolean, default: -> { false }
      attribute :size, :integer
      attribute :checksum, :string
      attribute :content, :string
      attribute :content_encoding, :string
      attribute :realized, :boolean, default: -> { false }
      attribute :diagnostics, Diagnostic, collection: true, default: -> { [] }

      def external?
        external == true
      end

      def checked?
        checked == true
      end

      def validated?
        validated == true
      end

      def realized?
        realized == true
      end

      def repaired?
        repaired == true
      end

      def missing?
        state == STATE_MISSING || (!external? && !checked?)
      end

      def invalid?
        state == STATE_INVALID
      end

      def ok?
        diagnostics.none?(&:error?)
      end

      def add_diagnostic(diagnostic)
        self.diagnostics ||= []
        diagnostics << diagnostic
        diagnostic
      end

      def error_diagnostics
        Array(diagnostics).select(&:error?)
      end

      def decoded_content
        return nil unless realized?

        if content_encoding == 'base64'
          Base64.strict_decode64(content.to_s)
        else
          content.to_s
        end
      end

      def to_s
        loc = line ? "#{source}:#{line}:#{column}" : source.to_s
        "#{kind} #{target.inspect} at #{loc} [#{state}]"
      end
    end
  end
end
