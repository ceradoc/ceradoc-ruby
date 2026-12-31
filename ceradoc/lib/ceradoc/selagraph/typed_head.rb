# frozen_string_literal: true

module Ceradoc
  module Selagraph
    # Reads the head of an edition 5 typed brace form. The head is
    # `type` followed by comma-separated `key: value` fields:
    #
    #   footnote, id: defectsmass
    #   image, path: "rice_images/rice_image1.png"
    #
    # Commas inside a quoted value or a nested bracket/brace belong to the
    # value. Values keep their authored spelling (a quoted value keeps its
    # quotes), the same way a brace entry's scalar value does.
    module TypedHead
      class << self
        # Returns `[type_name, fields]`, fields as {Model::NamedValue}.
        def parse(head)
          parts = split(head.to_s.strip)
          type_name = parts.shift.to_s.strip
          fields = parts.filter_map do |part|
            key, value = part.split(':', 2)
            next if value.nil?

            Model::NamedValue.new(name: key.strip, value: value.strip)
          end
          [type_name, fields]
        end

        private

        def split(text)
          parts = []
          current = +''
          quote = false
          escaped = false
          depth = 0
          text.each_char do |character|
            if escaped
              current << character
              escaped = false
            elsif character == '\\'
              current << character
              escaped = true
            elsif character == '"'
              quote = !quote
              current << character
            elsif !quote && ['(', '[', '{'].include?(character)
              depth += 1
              current << character
            elsif !quote && [')', ']', '}'].include?(character)
              depth -= 1 if depth.positive?
              current << character
            elsif character == ',' && !quote && depth.zero?
              parts << current
              current = +''
            else
              current << character
            end
          end
          parts << current
          parts.reject { |part| part.strip.empty? }
        end
      end
    end
  end
end
