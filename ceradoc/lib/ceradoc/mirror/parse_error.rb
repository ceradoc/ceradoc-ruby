# frozen_string_literal: true

module Ceradoc
  module Mirror
    # Raised when Mirror JSON/YAML input cannot be read as a Mirror
    # document. Subclasses {Ceradoc::ParseError} so callers that rescue
    # the shared hierarchy keep working while the Mirror lane carries the
    # same source/line/column context as the other text formats.
    class ParseError < Ceradoc::ParseError
      attr_reader :format

      def initialize(message, source: nil, line: nil, column: nil,
                     suggestion: nil, format: nil)
        @format = format
        super(message, source: source, line: line, column: column,
                       suggestion: suggestion)
      end
    end
  end
end
