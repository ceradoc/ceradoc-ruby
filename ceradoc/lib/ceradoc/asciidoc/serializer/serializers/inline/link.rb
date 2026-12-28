# frozen_string_literal: true

require 'uri'

module Ceradoc
  module AsciiDoc
    module Serializer
      module Serializers
        module Inline
          class Link < Base
            def to_adoc(model, _options = {})
              link = model.path.dup
              link = "link:#{link}" unless model.path&.match?(URI::DEFAULT_PARSER.make_regexp)

              name_empty = model.name.nil? || model.name.empty?
              title_empty = model.title.nil? || model.title.empty?
              valid_empty_name_link = link.start_with?(%r{https?://})
              # A link whose text is its own target is the bare-URL form:
              # `URL[URL]` repeats the address and rewrites `span:uri[URL]`
              # into `span:uri[URL[URL]]` (ceradoc-ruby#727).
              name_is_bare_url = model.name == model.path &&
                                 model.path&.match?(URI::DEFAULT_PARSER.make_regexp) &&
                                 !model.right_constrain

              link << if name_is_bare_url
                        ''
                      elsif name_empty && !title_empty
                        "[#{model.title}]"
                      elsif !name_empty
                        "[#{model.name}]"
                      elsif valid_empty_name_link && !model.right_constrain
                        ''
                      else
                        '[]'
                      end
              link
            end
          end
        end

        # Self-register this serializer
        ElementRegistry.register(Ceradoc::AsciiDoc::Model::Inline::Link, Inline::Link)
      end
    end
  end
end
