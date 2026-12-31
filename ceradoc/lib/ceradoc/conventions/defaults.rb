# frozen_string_literal: true

module Ceradoc
  module Conventions
    module Defaults
      LAYER = :default

      # The built-in convention tables, one per input format. The data is
      # the single source of truth for the format code that reads it (for
      # example AsciiDoc's admonition styles and block delimiters).
      BASE_TABLES = {
        asciidoc: {
          admonition_styles: %w[note tip warning caution important editor todo admonition].freeze,
          block_delimiters: {
            '-' => :source_code,
            '=' => :example,
            '_' => :quote,
            '*' => :sidebar,
            '.' => :literal,
            '+' => :pass
          }.freeze,
          paragraph_prefixes: {
            unordered_list: '* ',
            ordered_list: '. ',
            definition_list: ':: ',
            admonition: 'NOTE: '
          }.freeze,
          macros: %w[
            include embed image link footnote cite stem latexmath asciimath
            pass span term index-range index alt admitted deprecated domain
            preferred lang autonumber inherit
          ].freeze
        }.freeze,

        markdown: {
          admonition_styles: %w[note tip warning important caution].freeze,
          admonition_render_styles: %w[github gfm_alert container html].freeze,
          flavors: %w[commonmark gfm kramdown pandoc vitepress php_markdown_extra].freeze,
          paragraph_prefixes: {
            blockquote: '> ',
            unordered_list: '- ',
            ordered_list: '1. ',
            extension_block: '::: '
          }.freeze,
          directives: %w[include embed].freeze
        }.freeze,

        html: {
          tags: {
            section: 'section',
            header: 'header',
            paragraph: 'p',
            example: 'div',
            sidebar: 'aside',
            quote: 'blockquote',
            verse: 'div',
            listing: 'pre',
            literal: 'pre',
            source: 'pre',
            source_code: 'pre',
            open: 'div',
            horizontal_rule: 'hr',
            comment: 'div',
            pass: 'div',
            reviewer: 'div',
            ordered_list: 'ol',
            unordered_list: 'ul',
            list_item: 'li',
            description_list: 'dl',
            description_term: 'dt',
            description_detail: 'dd',
            ordered: 'ol',
            unordered: 'ul',
            definition: 'dl',
            table: 'table',
            table_row: 'tr',
            table_cell: 'td',
            table_header: 'th',
            bold: 'strong',
            italic: 'em',
            monospace: 'code',
            highlight: 'mark',
            superscript: 'sup',
            subscript: 'sub',
            underline: 'u',
            strikethrough: 'del',
            small_caps: 'span',
            link: 'a',
            xref: 'a',
            footnote: 'sup',
            span: 'span',
            term: 'span',
            quotation: 'q',
            small: 'small',
            stem: 'code',
            attribute_reference: 'span',
            anchor: 'a',
            cross_reference: 'a',
            image: 'img',
            video: 'video',
            audio: 'audio',
            break: 'hr',
            line_break: 'br',
            admonition: 'div'
          }.freeze
        }.freeze,

        latex: {
          section_commands: {
            'chapter' => 0,
            'section' => 1,
            'subsection' => 2,
            'subsubsection' => 3,
            'paragraph' => 4
          }.freeze,
          inline_styles: %w[bold italic monospace underline smallcaps strikethrough].freeze,
          metadata_attributes: %w[title author date documentclass].freeze
        }.freeze,

        rst: {
          adornments: %w[= - ~ ^ " ' ` : + * _ # < >].freeze,
          code_directives: %w[code code-block sourcecode highlight].freeze
        }.freeze,

        selagraph: {
          paragraph_prefixes: {
            section_heading: '~~ ',
            preamble_directive: '`',
            module_import: 'use '
          }.freeze,
          inline_delimiters: %w[{ } {:: :::].freeze
        }.freeze,

        cham: {
          paragraph_prefixes: {
            fence: '---',
            structural: '###',
            annotation_adoc: '==',
            annotation_md: '##',
            metadata: '@'
          }.freeze,
          markup_profiles: %w[canonical cjk].freeze
        }.freeze
      }.freeze

      # Mirror JSON and YAML share the same wire vocabulary (node types,
      # mark types and admonition names); each format gets its own entry
      # so per-format extensions stay independent.
      MIRROR_CONVENTIONS = {
        admonition_styles: %w[note tip warning important caution].freeze,
        node_types: %w[
          doc section clause annex content_section abstract foreword
          introduction acknowledgements terms definitions references sections
          preface floating_title heading paragraph sourcecode literal pass stem
          quote example sidebar abstract_block partintro_block open_block verse
          horizontal_rule thematic_break soft_break hard_break admonition
          bullet_list ordered_list list_item dl dt dd image figure caption
          include table table_head table_body table_row table_cell bibliography
          biblio_entry footnotes footnote_entry footnote_marker toc toc_entry
          comment text raw_inline frontmatter generic_block
        ].freeze,
        mark_types: %w[
          strong emphasis code underline strike subscript superscript highlight
          link xref stem
        ].freeze
      }.freeze

      raw_tables = BASE_TABLES.merge(
        mirror_json: MIRROR_CONVENTIONS,
        mirror_yaml: MIRROR_CONVENTIONS
      )

      # Deep-freeze every nested container and leaf while keeping the
      # public data shape identical to its literal definition.
      freeze_tree = lambda do |value|
        case value
        when Hash
          value.each_with_object({}) do |(key, child), frozen|
            frozen[freeze_tree.call(key)] = freeze_tree.call(child)
          end.freeze
        when Array
          value.map { |child| freeze_tree.call(child) }.freeze
        else
          value.frozen? ? value : value.dup.freeze
        end
      end

      # The complete table (every built-in format), deeply frozen so it can
      # be shared read-only across Ractors.
      TABLES = freeze_tree.call(raw_tables).freeze

      REGISTRY = begin
        registry = Registry.new(TABLES, layer: LAYER)
        RactorSupport.shareable_copy(registry) || registry
      end.freeze
    end
  end
end
