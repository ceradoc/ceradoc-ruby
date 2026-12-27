# frozen_string_literal: true

module Ceradoc
  module Watch
    # One rebuilt file's written output: where the source's conversion
    # landed under `--output-dir`. A frozen value object; the path
    # mirrors the source's path relative to the watched set's common
    # root, with the target extension.
    Output = Struct.new(:source, :path, keyword_init: true) do
      # @return [String] "source -> path", the line the CLI prints
      def to_s = "#{source} -> #{path}"
    end
  end
end
