# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Model
      module Block
        # Autoload block types lazily
        autoload :Core, "#{__dir__}/block/core"
        autoload :Example, "#{__dir__}/block/example"
        autoload :Literal, "#{__dir__}/block/literal"
        autoload :Listing, "#{__dir__}/block/listing"
        autoload :Open, "#{__dir__}/block/open"
        autoload :Pass, "#{__dir__}/block/pass"
        autoload :Quote, "#{__dir__}/block/quote"
        autoload :Side, "#{__dir__}/block/side"
        autoload :SourceCode, "#{__dir__}/block/source_code"
        autoload :ReviewerComment, "#{__dir__}/block/reviewer_comment"
      end
    end
  end
end
