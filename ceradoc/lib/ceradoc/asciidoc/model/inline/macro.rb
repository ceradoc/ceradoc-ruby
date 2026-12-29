# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Model
      module Inline
        # Metanorma inline macro: `name:target[text]`.
        #
        # Covers the targeted form of the Metanorma inline macros read from
        # AsciiDoc source: `span:class[text]`, `term:name[display]`,
        # `index:term[display]`, `alt:`/`admitted:`/`deprecated:`/`domain:`/
        # `preferred:name[text]`, `lang:code[text]` and
        # `autonumber:type[text]`.
        #
        # @!attribute [r] name
        #   @return [String] The macro keyword (`span`, `term`, `index`,
        #     `alt`, `admitted`, `deprecated`, `domain`, `preferred`, `lang`,
        #     `autonumber`)
        #
        # @!attribute [r] target
        #   @return [String] The macro target (the class list for `span:`,
        #     the language code for `lang:`, the numbering type for
        #     `autonumber:`)
        #
        # @!attribute [r] text
        #   @return [String, nil] The bracket text (the visible content)
        #
        class Macro < Base
          attribute :name, :string
          attribute :target, :string
          attribute :text, :string
        end
      end
    end
  end
end
