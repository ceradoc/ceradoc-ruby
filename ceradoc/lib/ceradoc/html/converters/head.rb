# frozen_string_literal: true

module Ceradoc
  module Html
    module Converters
      class Head < Base
        INSTANCE = new

        # The document's `<head>` is metadata, not a body element: its
        # `<title>` mirrors the CoreModel document title (the layout writes
        # it back on serialization, with a placeholder when the model has no
        # title), so reading it as a child DocumentElement would double the
        # document on a round trip. The body's leading h1 is the title source.
        def to_ceradoc(_node, _state = {})
          nil
        end
      end

      register :head, Head::INSTANCE
    end
  end
end
