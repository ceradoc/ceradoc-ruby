# frozen_string_literal: true

module Ceradoc
  module ExternalReferences
    # Optional exception validators may raise to attach a repair instruction
    # to the structured diagnostic the lifecycle reports for the failure.
    class ValidatorError < Ceradoc::Error
      attr_reader :repair, :code, :source, :line, :column

      def initialize(message, repair: nil, code: 'ref_validator_error',
                     source: nil, line: nil, column: nil)
        @repair = repair
        @code = code
        @source = source
        @line = line
        @column = column
        super(message)
      end
    end
  end
end
