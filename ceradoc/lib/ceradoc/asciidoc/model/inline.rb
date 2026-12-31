# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Model
      module Inline
        # Autoload inline elements lazily
        autoload :Base, "#{__dir__}/inline/base"
        autoload :Anchor, "#{__dir__}/inline/anchor"
        autoload :AttributeReference, "#{__dir__}/inline/attribute_reference"
        autoload :Bold, "#{__dir__}/inline/bold"
        autoload :Italic, "#{__dir__}/inline/italic"
        autoload :CrossReference, "#{__dir__}/inline/cross_reference"
        autoload :CrossReferenceArg, "#{__dir__}/inline/cross_reference_arg"
        autoload :Citation, "#{__dir__}/inline/citation"
        autoload :Monospace, "#{__dir__}/inline/monospace"
        autoload :Link, "#{__dir__}/inline/link"
        autoload :Macro, "#{__dir__}/inline/macro"
        autoload :Quotation, "#{__dir__}/inline/quotation"
        autoload :Highlight, "#{__dir__}/inline/highlight"
        autoload :Subscript, "#{__dir__}/inline/subscript"
        autoload :Superscript, "#{__dir__}/inline/superscript"
        autoload :HardLineBreak, "#{__dir__}/inline/hard_line_break"
        autoload :Span, "#{__dir__}/inline/span"
        autoload :Footnote, "#{__dir__}/inline/footnote"
        autoload :Underline, "#{__dir__}/inline/underline"
        autoload :Small, "#{__dir__}/inline/small"
        autoload :Strikethrough, "#{__dir__}/inline/strikethrough"
        autoload :Stem, "#{__dir__}/inline/stem"
        autoload :Passthrough, "#{__dir__}/inline/passthrough"
      end
    end
  end
end
