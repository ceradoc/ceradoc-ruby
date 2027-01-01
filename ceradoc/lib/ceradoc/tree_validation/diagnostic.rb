# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module TreeValidation
    # Structured tree-validation diagnostic: code, severity, source span
    # (document, line, column), element id/path and message.
    class Diagnostic < Lutaml::Model::Serializable
      SEVERITY_ERROR = 'error'
      SEVERITY_WARNING = 'warning'
      SEVERITY_INFO = 'info'

      attribute :code, :string
      attribute :severity, :string, default: -> { SEVERITY_ERROR }
      attribute :message, :string
      attribute :element_id, :string
      attribute :path, :string
      attribute :source, :string
      attribute :line, :integer
      attribute :column, :integer
      attribute :repair, :string

      def error?
        severity == SEVERITY_ERROR
      end

      def warning?
        severity == SEVERITY_WARNING
      end

      def info?
        severity == SEVERITY_INFO
      end

      def location
        return nil if source.nil?

        line.nil? ? source : "#{source}:#{line}:#{column}"
      end

      def to_s
        prefix = location ? "#{location}: " : ''
        "#{prefix}[#{code}] #{message}"
      end
    end
  end
end
