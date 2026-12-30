# frozen_string_literal: true

require 'digest'

module Ceradoc
  class Cache
    # The sealed grammar artifact checksum of each format a conversion
    # involves (#763). The artifact paths are the parsers' own
    # ARTIFACT_PATH constants; a format without a sealed artifact (html,
    # docx, ...) contributes none. Digests are memoized per path and
    # invalidation signature (mtime, size), so a batch hashes each
    # artifact once.
    module Artifacts
      # Normalized format name => the parser constant holding its sealed
      # artifact path. Lazily resolved so the parsers load only when a
      # key for that format is computed.
      PATHS = {
        'asciidoc' => -> { Ceradoc::AsciiDoc::Parser::GrammarBackend::ARTIFACT_PATH },
        'markdown' => -> { Ceradoc::Markdown::Parser::Grammar::ARTIFACT_PATH },
        'cham' => -> { Ceradoc::Cham::Parser::ARTIFACT_PATH },
        'latex' => -> { Ceradoc::Latex::Parser::ARTIFACT_PATH },
        'rst' => -> { Ceradoc::Rst::Parser::ARTIFACT_PATH },
        'selagraph' => -> { Ceradoc::Selagraph::Parser::ARTIFACT_PATH }
      }.freeze

      @digests = {}
      @lock = Mutex.new

      class << self
        # @param formats [Array<Symbol, String, nil>] formats involved
        # @return [Hash{String => String}] format => SHA-256 hex digest
        def checksums(*formats)
          formats.compact.map { |format| Key.normalize_format(format) }.uniq.sort
                 .filter_map { |format| checksum_entry(format) }.to_h
        end

        # @param format [String] normalized format name
        # @return [String, nil] the artifact path, nil for a format with no artifact
        def path_for(format)
          resolver = PATHS[format]
          return nil unless resolver

          resolver.call
        rescue NameError, LoadError
          nil
        end

        # @param path [String] artifact file path
        # @return [String] SHA-256 hex digest of the artifact file
        def checksum(path)
          signature = [File.mtime(path).to_f, File.size(path)]
          cached = cached_digest(path, signature)
          return cached if cached

          digest = ::Digest::SHA256.file(path).hexdigest
          @lock.synchronize { @digests[path] = [signature, digest] }
          digest
        end

        private

        def checksum_entry(format)
          path = path_for(format)
          [format, checksum(path)] if path
        end

        def cached_digest(path, signature)
          @lock.synchronize do
            cached = @digests[path]
            cached[1] if cached && cached[0] == signature
          end
        end
      end
    end
  end
end
