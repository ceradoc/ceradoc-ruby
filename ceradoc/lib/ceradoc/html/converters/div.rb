# frozen_string_literal: true

module Ceradoc
  module Html
    module Converters
      class Div < Base
        INSTANCE = new

        def to_ceradoc(node, state = {})
          id = node['id']
          contents = treat_children_ceradoc(node, state)

          # The Ceradoc HTML layout wraps the document body in
          # <div class="document">; reading that wrapper back as an
          # OpenBlock would double-nest a round-tripped document.
          return contents if Array(node['class'].to_s.split).include?('document')

          Ceradoc::CoreModel::OpenBlock.new(
            children: contents,
            id: id
          )
        end
      end

      register :div, Div::INSTANCE
    end
  end
end
