# frozen_string_literal: true

module Ceradoc
  module Mcp
    module Resources
      # The `ceradoc://docs/<page>` resource (#766): the documentation
      # pages as their source text (AsciiDoc or Markdown).
      #
      # `resources/list` enumerates the reference pages
      # (`docs/_references`); `resources/read` resolves a page name in
      # any docs collection (`_references`, `_guides`, `_tutorials`,
      # `_pages`) or an explicit docs-relative path such as
      # `_references/mcp`, with or without the `.adoc`/`.md` extension.
      #
      # The docs directory is `CERADOC_DOCS_DIR` when set, else the
      # repository's `docs/` directory relative to this library. An
      # installed gem without that directory answers unknown pages with
      # ResourceNotFound.
      class Docs < Resource
        # The URI prefix of every docs resource.
        PREFIX = 'ceradoc://docs/'

        # The docs collection `resources/list` enumerates.
        COLLECTION = '_references'

        # The collections a bare page name is looked up in, in order.
        COLLECTIONS = %w[_references _guides _tutorials _pages].freeze

        # The page file extensions, in lookup order.
        EXTENSIONS = %w[.adoc .md].freeze

        class << self
          def description
            'Ceradoc documentation pages, as their source text.'
          end

          def matches?(uri)
            uri.start_with?(PREFIX)
          end

          def definitions
            reference_pages.map do |page, path|
              { 'uri' => "#{PREFIX}#{page}", 'name' => page,
                'description' => "Ceradoc reference documentation: #{page}",
                'mimeType' => mime_type(path) }
            end
          end

          def templates
            [{ 'uriTemplate' => "#{PREFIX}{page}", 'name' => 'docs',
               'description' => 'A Ceradoc documentation page by name (for example mcp, cli-commands).',
               'mimeType' => 'text/plain' }]
          end

          def read(uri, **)
            path = resolve(uri.delete_prefix(PREFIX))
            raise ResourceNotFound, "Resource not found: #{uri}" unless path

            { 'uri' => uri, 'mimeType' => mime_type(path), 'text' => File.read(path) }
          end

          # The docs directory: `CERADOC_DOCS_DIR` when set, else the
          # repository's `docs/` directory.
          #
          # @return [String]
          def root
            ENV.fetch('CERADOC_DOCS_DIR', File.expand_path('../../../../../docs', __dir__))
          end

          private

          # The reference pages in `resources/list` order: basename ->
          # absolute path.
          def reference_pages
            dir = File.join(root, COLLECTION)
            return [] unless File.directory?(dir)

            Dir.children(dir).sort.filter_map do |entry|
              path = File.join(dir, entry)
              next unless File.file?(path) && EXTENSIONS.include?(File.extname(entry))

              [File.basename(entry, File.extname(entry)), path]
            end
          end

          # The absolute path of +page+ inside the docs directory, or nil.
          def resolve(page)
            return nil if page.empty? || page.start_with?('/')

            base = File.expand_path(root)
            candidates(page).filter_map { |candidate| inside(candidate, base) }.first
          end

          # Every candidate path for +page+: an explicit docs-relative
          # path first, then the page under each collection, trying the
          # page with each extension when it carries none of its own.
          def candidates(page)
            names = EXTENSIONS.any? { |ext| page.end_with?(ext) } ? [page] : EXTENSIONS.map { |ext| "#{page}#{ext}" }
            (names + COLLECTIONS.product(names).map { |collection, name| File.join(collection, name) })
              .map { |name| File.join(root, name) }
          end

          # The expanded path of +candidate+ when it is an existing file
          # inside +base+, else nil.
          def inside(candidate, base)
            full = File.expand_path(candidate)
            return nil unless full.start_with?("#{base}#{File::SEPARATOR}") || full == base
            return nil unless File.file?(full)

            full
          end

          def mime_type(path)
            File.extname(path) == '.md' ? 'text/markdown' : 'text/asciidoc'
          end
        end
      end
    end
  end
end
