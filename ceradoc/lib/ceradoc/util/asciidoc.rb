# frozen_string_literal: true

module Ceradoc
  module Util
    # AsciiDoc-specific utility functions
    module AsciiDoc
      # Serialize a Ceradoc model to AsciiDoc string
      #
      # @param model [Object] The model to serialize
      # @return [String] The AsciiDoc representation
      #
      # @example Serialize a document
      #   serialize(document)  # => "= Title\n\nContent"
      #
      def self.serialize(model)
        return '' if model.nil?
        return model if model.is_a?(String)

        case model
        when Ceradoc::AsciiDoc::Model::Base
          model.to_adoc
        when Array
          model.map { |item| serialize(item) }.join("\n")
        when Hash
          model.map { |k, v| "#{k}: #{serialize(v)}" }.join("\n")
        else
          model.to_s
        end
      end

      # Escape special AsciiDoc characters in content
      #
      # @param content [String] The content to escape
      # @param escape_chars [Array<String>] Characters to escape (e.g., ["*", "_", "#"])
      # @return [String] The escaped content
      #
      # @example Escape asterisks for bold text
      #   escape_characters("2 * 3 = 6", escape_chars: ["*"])
      #   # => "2 \\* 3 = 6"
      #
      def self.escape_characters(content, escape_chars: [])
        return '' if content.nil?
        return content if escape_chars.empty?

        result = content.to_s
        escape_chars.each do |char|
          # Escape the character with backslash, but only if not already escaped
          result = result.gsub(/(?<!\\)#{Regexp.escape(char)}/, "\\#{char}")
        end
        result
      end

      # Escape delimiter characters in plain-text content so the text
      # survives a reparse (#92): `__x__`, `**x**`, `x~2~` and `` `x` ``
      # would otherwise re-enter as formatting. Runs of two or more
      # delimiters (`__`, `**`, `~~`) are dangerous anywhere; a single
      # `*`, `_` or `~` only forms a constrained pair at a
      # boundary/word transition; `^` and `` ` `` attach to words.
      def self.escape_text_delimiters(text)
        return '' if text.nil?

        text = escape_hash_delimiters(text.to_s)
        text.gsub(/(?<!\\)[`*_~^]+/) do |run|
          match = Regexp.last_match
          dangerous =
            case run[0]
            when '`'
              true
            when '^'
              word_transition?(text, match)
            else
              run.length >= 2 || word_transition?(text, match)
            end
          dangerous ? run.chars.map { |c| "\\#{c}" }.join : run
        end
      end

      WHITESPACE = /\s/
      WORD_CHAR = /[[:word:]]/
      PUNCT_CHAR = /[[:punct:]]/
      private_constant :WHITESPACE, :WORD_CHAR, :PUNCT_CHAR

      # A delimiter run at [start, stop) is dangerous when it can open
      # a pair (boundary on its left, word char on its right) or close
      # one (word char on its left, boundary-or-punctuation on its
      # right — AsciiDoc lets a closing delimiter precede punctuation).
      def self.word_transition?(text, match)
        start = match.begin(0)
        stop = match.end(0)
        before = start.zero? ? nil : text[start - 1]
        after = stop >= text.length ? nil : text[stop]

        opens = boundary?(before) && word?(after)
        closes = word?(before) && (boundary?(after) || punctuation?(after))
        opens || closes
      end

      def self.boundary?(char)
        char.nil? || char.match?(WHITESPACE)
      end

      def self.word?(char)
        !char.nil? && char.match?(WORD_CHAR)
      end

      def self.punctuation?(char)
        !char.nil? && char.match?(PUNCT_CHAR)
      end

      # Escape plain-text `#` characters that could form AsciiDoc highlight
      # markup on re-parse (ceradoc-ruby#719): `##text##` for a run of two
      # or more paired with a later `##` run on the same line, and `#text#`
      # when the opener is not preceded by a word character, the content is
      # not empty, and the closer is not followed by a word character. A
      # lone `#` with no partner (e.g. `#376`) is left untouched.
      def self.escape_hash_delimiters(text)
        chars = text.chars
        dangerous = Array.new(chars.length, false)
        i = 0
        while i < chars.length
          unless chars[i] == '#' && (i.zero? || chars[i - 1] != '\\')
            i += 1
            next
          end

          stop = i
          stop += 1 while stop < chars.length && chars[stop] == '#'
          if stop - i >= 2
            closing = hash_unconstrained_close(chars, stop)
            if closing
              (i...stop).each { |k| dangerous[k] = true }
              (closing...hash_run_end(chars, closing)).each { |k| dangerous[k] = true }
            end
          elsif i.zero? || !word?(chars[i - 1])
            closer = hash_pair_closer(chars, i)
            if closer
              dangerous[i] = true
              dangerous[closer] = true
            end
          end
          i = stop
        end

        chars.each_with_index.map do |char, index|
          dangerous[index] ? "\\#{char}" : char
        end.join
      end

      # The index of the unescaped closing `#` that pairs with the opening
      # `#` at +index+, or nil when the `#` opens no constrained highlight
      # pair on the same line.
      def self.hash_pair_closer(chars, index)
        first = chars[index + 1]
        return nil if first.nil? || first == '#' || first == "\n"

        closer = index + 2
        closer += 1 while closer < chars.length && chars[closer] != "\n" && chars[closer] != '#'
        return nil unless closer < chars.length && chars[closer] == '#'
        return nil if chars[closer - 1] == '\\'
        return nil unless closer > index + 1

        after = chars[closer + 1]
        return nil if after == '#' || (!after.nil? && word?(after))

        closer
      end

      def self.hash_run_end(chars, start)
        stop = start
        stop += 1 while stop < chars.length && chars[stop] == '#'
        stop
      end

      # The start of the `##` run that closes the unconstrained highlight
      # opened at the run ending at +stop+, or nil when no closing run
      # follows on the same line.
      def self.hash_unconstrained_close(chars, stop)
        return nil if stop >= chars.length || chars[stop] == "\n"

        k = stop
        k += 1 while k < chars.length && chars[k] != "\n" && chars[k] != '#'
        return nil unless k < chars.length && chars[k] == '#'
        return nil if k.positive? && chars[k - 1] == '\\'
        return nil unless hash_run_end(chars, k) - k >= 2

        k
      end
      private_class_method :hash_pair_closer, :hash_run_end, :hash_unconstrained_close

      # Unescape AsciiDoc characters in content
      #
      # @param content [String] The content to unescape
      # @param escape_chars [Array<String>] Characters to unescape
      # @return [String] The unescaped content
      #
      def self.unescape_characters(content, escape_chars: [])
        return '' if content.nil?
        return content if escape_chars.empty?

        result = content.to_s
        escape_chars.each do |char|
          result = result.gsub("\\#{char}", char)
        end
        result
      end
    end
  end
end
