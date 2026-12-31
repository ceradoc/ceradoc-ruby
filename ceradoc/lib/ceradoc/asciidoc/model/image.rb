# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Model
      module Image
        # Autoload image types lazily
        autoload :Core, "#{__dir__}/image/core"
        autoload :InlineImage, "#{__dir__}/image/inline_image"
        autoload :BlockImage, "#{__dir__}/image/block_image"
        autoload :AttributeExtractor, "#{__dir__}/image/attribute_extractor"
      end
    end
  end
end
