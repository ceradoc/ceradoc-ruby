# frozen_string_literal: true

require 'digest'
require 'json'

module Ceradoc
  class Cache
    # Content-addressed conversion cache key (#763): a SHA-256 digest
    # over everything that determines the converted bytes — the input
    # bytes, the source and target formats, the normalized conversion
    # options, the Ceradoc version and the sealed grammar artifact
    # checksums of the formats involved. The same inputs always give the
    # same key; a different option, version or artifact gives a different
    # one.
    module Key
      # Bump when the key encoding changes, so older entries never match.
      VERSION = 1

      # Format aliases mirroring the built-in format registrations, so
      # `adoc` and `asciidoc` key the same lane.
      FORMAT_ALIASES = {
        'adoc' => 'asciidoc', 'asciidoc' => 'asciidoc',
        'md' => 'markdown', 'markdown' => 'markdown',
        'mdown' => 'markdown', 'mkd' => 'markdown',
        'htm' => 'html', 'html' => 'html',
        'tex' => 'latex', 'latex' => 'latex',
        'restructuredtext' => 'rst', 'rst' => 'rst',
        'sel' => 'selagraph', 'selagraph' => 'selagraph',
        'cham' => 'cham', 'docx' => 'docx', 'odt' => 'odt',
        'oscal' => 'oscal', 'mirror_json' => 'mirror_json',
        'mirror_yaml' => 'mirror_yaml'
      }.freeze

      module_function

      # @param input [String] the input bytes
      # @param from [Symbol, String] source format
      # @param to [Symbol, String] target format
      # @param options [Hash] conversion options
      # @param version [String] Ceradoc version
      # @param artifacts [Hash, nil] sealed artifact checksums to use in
      #   place of the real ones (format => checksum)
      # @return [String] 64-hex SHA-256 digest
      def build(input:, from:, to:, options: {}, version: Ceradoc::VERSION, artifacts: nil)
        digest = ::Digest::SHA256.new
        feed(digest, 'ceradoc-conversion-cache')
        feed(digest, VERSION)
        feed(digest, version)
        feed(digest, normalize_format(from))
        feed(digest, normalize_format(to))
        feed(digest, canonical_options(options))
        artifact_checksums(from, to, artifacts).each do |format, checksum|
          feed(digest, format)
          feed(digest, checksum)
        end
        feed(digest, input.to_s.b)
        digest.hexdigest
      end

      # Normalize a format name the way the built-in format registrations
      # do: lowercase, alias to the canonical name.
      #
      # @param format [Symbol, String, nil]
      # @return [String, nil]
      def normalize_format(format)
        return nil if format.nil?

        name = format.to_s.downcase
        FORMAT_ALIASES.fetch(name, name)
      end

      # Canonical JSON for conversion options: string keys sorted
      # recursively and symbol values as strings, so key order and
      # symbol-vs-string spelling do not change the key.
      #
      # @param options [Hash]
      # @return [String]
      def canonical_options(options)
        JSON.generate(normalize_options(options || {}))
      end

      def normalize_options(options)
        options.to_h.map { |key, value| [key.to_s, normalize_value(value)] }
               .sort_by(&:first).to_h
      end

      def normalize_value(value)
        case value
        when Hash then normalize_options(value)
        when Array then value.map { |entry| normalize_value(entry) }
        when Symbol then value.to_s
        when String, Numeric, true, false, nil then value
        else value.to_s
        end
      end

      def artifact_checksums(from, to, artifacts)
        map = artifacts || Artifacts.checksums(from, to)
        map.map { |format, checksum| [format.to_s, checksum.to_s] }.sort
      end

      # Length-prefix every field so concatenation is unambiguous.
      def feed(digest, value)
        bytes = value.to_s.b
        digest << bytes.bytesize.to_s << ':' << bytes << "\0"
        digest
      end
    end
  end
end
