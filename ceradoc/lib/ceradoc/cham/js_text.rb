# frozen_string_literal: true

module Ceradoc
  module Cham
    # ECMAScript string semantics the CHAM reference implementation relies
    # on: `String#trim`/`String#trimStart` whitespace and `String#length`
    # UTF-16 code-unit indexing.
    module JsText
      # ECMAScript WhiteSpace + LineTerminator + U+FEFF (ZWNBSP).
      JS_WS_CHARS = "\u0009\u000A\u000B\u000C\u000D\u0020\u00A0\u1680" \
                    "\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF"
      TRIMMABLE = "[#{JS_WS_CHARS}]".freeze
      TRIM_LEADING = /\A#{TRIMMABLE}+/
      TRIM_TRAILING = /#{TRIMMABLE}+\z/
      LEADING_WS = /\A#{TRIMMABLE}/
      SPLIT_WS = /\A#{TRIMMABLE}/
      # `==` followed by whitespace (AsciiDoc-style section heading).
      ADOC_HEADING = /\A==#{TRIMMABLE}/
      # Any character outside the whitespace set (first-content search).
      NON_WHITESPACE = /[^#{JS_WS_CHARS}]/
      # Arbitrary whitespace separator for `String#split`.
      WHITESPACE_SPLIT = /#{TRIMMABLE}/

      module_function

      # JavaScript `String.prototype.trim`.
      def trim(text)
        text.to_s.sub(TRIM_LEADING, '').sub(TRIM_TRAILING, '')
      end

      # JavaScript `String.prototype.trimStart`.
      def ltrim(text)
        text.to_s.sub(TRIM_LEADING, '')
      end

      # JavaScript regex `\s` test for a single character.
      def whitespace?(char)
        !char.nil? && SPLIT_WS.match?(char)
      end

      # JavaScript `String#length`: UTF-16 code units.
      def utf16_length(text)
        str = text.to_s
        str.length + str.each_char.count { |c| c.ord > 0xFFFF }
      end

      # Convert a UTF-16 code-unit offset into a Ruby character index.
      def utf16_to_char_index(text, units)
        str = text.to_s
        target = units.to_i
        return 0 if target <= 0

        acc = 0
        str.each_char.with_index do |c, index|
          return index if acc >= target

          acc += c.ord > 0xFFFF ? 2 : 1
        end
        str.length
      end
    end
  end
end
