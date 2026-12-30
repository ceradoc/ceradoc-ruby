# frozen_string_literal: true

module Ceradoc
  module Lsp
    # The server's in-memory document store (#710), keyed by document
    # URI: what the editor has open, with the text its latest
    # `didOpen` / `didChange` delivered. Documents are values — a
    # change replaces the stored document rather than mutating it.
    class DocumentStore
      def initialize
        @documents = {}
      end

      # @param document [Ceradoc::Lsp::Document] the didOpen text document
      # @return [Ceradoc::Lsp::Document] the opened document
      def open(document)
        @documents[document.uri] = document
      end

      # Full-document sync: the last content change carries the whole
      # new text; the identifier carries the new version. A change with
      # no content edits keeps the current text.
      #
      # @param identifier [Ceradoc::Lsp::Protocol::VersionedTextDocumentIdentifier]
      # @param changes [Array<Ceradoc::Lsp::Protocol::TextDocumentContentChangeEvent>]
      # @return [Ceradoc::Lsp::Document, nil] the updated document, nil
      #   when the client changed a document it never opened
      def change(identifier, changes)
        current = fetch(identifier.uri)
        return nil if current.nil?

        last_change = changes.last
        @documents[identifier.uri] = Document.new(
          uri: current.uri,
          language_id: current.language_id,
          version: identifier.version,
          text: last_change ? last_change.text.to_s : current.text
        )
      end

      # @return [Ceradoc::Lsp::Document, nil] the removed document
      def close(uri)
        @documents.delete(uri)
      end

      # @return [Ceradoc::Lsp::Document, nil]
      def fetch(uri)
        @documents[uri]
      end

      def uris
        @documents.keys
      end

      # @return [Array<Ceradoc::Lsp::Document>] the open documents, in
      #   open order — the workspace navigation index (#764) starts here
      def documents
        @documents.values
      end
    end
  end
end
