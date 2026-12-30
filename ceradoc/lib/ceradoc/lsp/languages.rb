# frozen_string_literal: true

require 'uri'

module Ceradoc
  module Lsp
    # Editor language id (and, as a fallback, URI extension) to Ceradoc
    # format (#710). The mapping is the CLI's own: a language id goes
    # through Ceradoc.normalize_format — the alias table that already
    # maps `adoc` to `asciidoc` and `md` to `markdown` — and an
    # unrecognized id falls back to the extension of the document's
    # file URI through Ceradoc.detect_format. Only a format this install
    # can parse is ever answered.
    module Languages
      module_function

      # @param document [Ceradoc::Lsp::Document]
      # @return [Symbol, nil] the registered, parseable format, or nil
      #   when the editor's language id and URI extension both say
      #   nothing this install reads
      def format_for(document)
        from_language_id(document.language_id) || from_uri(document.uri)
      end

      def from_language_id(language_id)
        registered(Ceradoc.normalize_format(language_id))
      end

      def from_uri(uri)
        path = path_of(uri)
        return nil if path.nil?

        registered(Ceradoc.detect_format(path))
      end

      # A format module this install can parse (nil for an unknown or
      # output-only format).
      def registered(format)
        return nil if format.nil?

        Ceradoc.parse_format?(format) ? format : nil
      end

      # A file URI's path, unescaped; nil for anything else.
      def path_of(uri)
        parsed = URI.parse(uri.to_s)
        return nil unless parsed.scheme == 'file' && parsed.path

        path = URI::DEFAULT_PARSER.unescape(parsed.path)
        path.sub(%r{\A/([A-Za-z]:)}, '\1')
      rescue URI::InvalidURIError
        nil
      end

      # The directory of a file URI's path; nil for anything else.
      def dir_of(uri)
        path = path_of(uri)
        path && File.dirname(path)
      end

      # The file URI of an absolute (or current-directory-relative) path.
      def uri_of(path)
        expanded = File.expand_path(path).tr('\\', '/')
        expanded = "/#{expanded}" unless expanded.start_with?('/')
        "file://#{URI::DEFAULT_PARSER.escape(expanded)}"
      end
    end
  end
end
