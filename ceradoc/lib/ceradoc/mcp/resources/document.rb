# frozen_string_literal: true

require 'uri'

module Ceradoc
  module Mcp
    module Resources
      # The `ceradoc://document/<path>` resource (#766): a local document
      # parsed to its canonical CoreModel, as JSON.
      #
      # A document is readable only from the server's allowed roots (the
      # working directory by default): a relative path is resolved
      # against the first root, and a read must land inside a root after
      # symlink resolution. A path outside the roots answers as an
      # unknown resource, so the resource surface cannot roam the
      # filesystem beyond the roots it was given.
      class Document < Resource
        # The URI prefix of every document resource.
        PREFIX = 'ceradoc://document/'

        # The CoreModel is the generated JSON document.
        MIME_TYPE = 'application/json'

        class << self
          def description
            'A local document parsed into the canonical CoreModel, as JSON.'
          end

          def matches?(uri)
            uri.start_with?(PREFIX)
          end

          def templates
            [{ 'uriTemplate' => "#{PREFIX}{path}", 'name' => 'document',
               'description' => 'A local document path within an allowed root, parsed to CoreModel JSON.',
               'mimeType' => MIME_TYPE }]
          end

          # The directories document reads are confined to when the
          # server was given none.
          #
          # @return [Array<String>]
          def default_roots
            [Dir.pwd]
          end

          def read(uri, roots: nil)
            path = allowed_path(decode(uri.delete_prefix(PREFIX)), roots || default_roots)
            raise ResourceNotFound, "Resource not found: #{uri}" unless path

            document = Ceradoc.parse_file(path)
            { 'uri' => uri, 'mimeType' => MIME_TYPE, 'text' => document.to_json }
          end

          private

          # The URI path segment decoded as a filesystem path (`%20` and
          # friends); `+` stays a literal plus, as in a URL path.
          def decode(segment)
            URI.decode_uri_component(segment)
          end

          # The real path of the document +path+ names when it exists and
          # lies inside one of +roots+, else nil.
          def allowed_path(path, roots)
            return nil if path.empty?

            root_paths = Array(roots).map { |root| real(root) }.compact
            return nil if root_paths.empty?

            full = File.expand_path(path, root_paths.first)
            return nil unless File.file?(full)

            resolved = real(full)
            return nil unless resolved && root_paths.any? { |root| inside?(resolved, root) }

            resolved
          end

          # The real path of +path+, or nil when it does not exist.
          def real(path)
            File.realpath(path)
          rescue SystemCallError
            nil
          end

          # Whether +path+ is +root+ or lies beneath it.
          def inside?(path, root)
            path == root || path.start_with?("#{root}#{File::SEPARATOR}")
          end
        end
      end
    end
  end
end
