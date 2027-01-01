# frozen_string_literal: true

require 'lutaml/model'

module Ceradoc
  module ExternalReferences
    # One structured external-reference diagnostic: identity, severity,
    # source span (document/path, line, column), target and the validator
    # that produced it. +repair+ carries an optional repair instruction
    # (e.g. a Claricle repair command/path) supplied by a validator hook.
    class Diagnostic < Lutaml::Model::Serializable
      SEVERITY_ERROR = 'error'
      SEVERITY_WARNING = 'warning'
      SEVERITY_INFO = 'info'

      attribute :code, :string
      attribute :severity, :string, default: -> { SEVERITY_ERROR }
      attribute :message, :string
      attribute :source, :string
      attribute :line, :integer
      attribute :column, :integer
      attribute :target, :string
      attribute :element_id, :string
      attribute :element_path, :string
      attribute :validator, :string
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
