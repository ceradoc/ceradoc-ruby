# frozen_string_literal: true

module Ceradoc
  module Html
    module Drop
      # Drops a single-line comment. Comments are editorial notes and never
      # render; the drop exists so CommentLine resolves through the same
      # model-to-drop table as every other node instead of the generic
      # fallback.
      class CommentLineDrop < Base
        def text
          ''
        end

        def renders_text?
          true
        end
      end

      CommentLineDrop.for_model CoreModel::CommentLine
    end
  end
end
