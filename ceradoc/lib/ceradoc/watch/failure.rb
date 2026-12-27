# frozen_string_literal: true

module Ceradoc
  module Watch
    # One rebuilt file that could not be converted: the file and the
    # error as "#{class}: #{message}". A failure is data — a pass never
    # raises out of a single file, so one broken document neither stops
    # the rest of the pass nor the watch.
    Failure = Struct.new(:path, :message, keyword_init: true) do
      # @return [String] "path: message", the line the CLI reports
      def to_s = "#{path}: #{message}"
    end
  end
end
