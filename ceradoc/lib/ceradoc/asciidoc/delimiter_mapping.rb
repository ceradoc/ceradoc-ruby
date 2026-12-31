# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module DelimiterMapping
      # The AsciiDoc block-delimiter convention, read from the shared
      # convention table (#804) so the data has one source of truth.
      CHAR_TO_SEMANTIC = Ceradoc::Conventions.default_registry
                                             .fetch(:asciidoc, :block_delimiters)
    end
  end
end
