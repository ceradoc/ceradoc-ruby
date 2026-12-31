# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Serializer
      module Serializers
        # Autoload inline serializers
        module Inline
          autoload :Anchor, "#{__dir__}/inline/anchor"
          autoload :AttributeReference, "#{__dir__}/inline/attribute_reference"
          autoload :CrossReference, "#{__dir__}/inline/cross_reference"
          autoload :CrossReferenceArg, "#{__dir__}/inline/cross_reference_arg"
          autoload :Citation, "#{__dir__}/inline/citation"
          autoload :Footnote, "#{__dir__}/inline/footnote"
          autoload :HardLineBreak, "#{__dir__}/inline/hard_line_break"
          autoload :Wrap, "#{__dir__}/inline/wrap"
          autoload :Link, "#{__dir__}/inline/link"
          autoload :Macro, "#{__dir__}/inline/macro"
          autoload :Quotation, "#{__dir__}/inline/quotation"
          autoload :Span, "#{__dir__}/inline/span"
          autoload :Stem, "#{__dir__}/inline/stem"
          autoload :Strikethrough, "#{__dir__}/inline/strikethrough"
        end
      end
    end
  end
end
