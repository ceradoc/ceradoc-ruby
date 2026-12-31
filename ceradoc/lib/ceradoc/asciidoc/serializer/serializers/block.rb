# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Serializer
      module Serializers
        # Autoload block serializers
        module Block
          autoload :Core, "#{__dir__}/block/core"
          autoload :Declared, "#{__dir__}/block/declared"
          autoload :Example, "#{__dir__}/block/example"
          autoload :Listing, "#{__dir__}/block/listing"
          autoload :Literal, "#{__dir__}/block/literal"
          autoload :Open, "#{__dir__}/block/open"
          autoload :Pass, "#{__dir__}/block/pass"
          autoload :Quote, "#{__dir__}/block/quote"
          autoload :ReviewerComment, "#{__dir__}/block/reviewer_comment"
          autoload :Side, "#{__dir__}/block/side"
          autoload :SourceCode, "#{__dir__}/block/source_code"
        end
      end
    end
  end
end
