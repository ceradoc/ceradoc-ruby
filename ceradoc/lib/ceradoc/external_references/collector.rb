# frozen_string_literal: true

module Ceradoc
  module ExternalReferences
    # Reuses the reference collector's document/include traversal to find
    # every external reference occurrence in a document set: includes,
    # embeds, images, snippets, local links and data files named by block
    # attributes (+data=+, +config_yaml=+). Each occurrence becomes a typed
    # {Reference} node with its source span and resolved path/URI.
    class Collector < Ceradoc::Refs::Collector
      BLOCK_FILE_ATTRIBUTES = %w[data config_yaml context changes_data].freeze
      REMOTE_SCHEME = /\A(?:https?|ftp|mailto|data|urn):/i

      attr_reader :references

      def initialize(context: Ceradoc.context, allow_unsafe: false,
                     base_dir: nil, resolver: nil)
        super
        @external_allow_unsafe = allow_unsafe
        @external_root_base_dir = base_dir && File.expand_path(base_dir)
        @references = []
        @external_source_lines = {}
        @external_root_by_path = {}
        @external_root_stack = []
      end

      # Collect from a document set (paths / SourceGraph) or directly from a
      # CoreModel tree.
      def collect(sources, source: nil, base_dir: nil)
        if sources.is_a?(Ceradoc::CoreModel::Base)
          path = source || '<memory>'
          root = base_dir ||
                 (source ? File.dirname(File.expand_path(source)) : Dir.pwd)
          collect_core(sources, path: path, base_dir: File.expand_path(root))
        else
          super(sources)
        end
        self
      end

      private

      def collect_node(node, document, format, base_dir, line,
                       explicit_lookup, default_explicit)
        super
        extract_reference(node, document, base_dir, line)
      end

      def collect_core(core, path:, base_dir:)
        document = Ceradoc::Refs::Collector::Document.new(
          path: path, core: core, events: [], xrefs: [], images: [],
          anchor_keys: {}
        )
        @documents[path] = document
        @edges[path] = []
        @external_root_by_path[path] = [path, base_dir]
        walk(core) do |node, line|
          extract_reference(node, document, base_dir, line)
        end
      end

      # Every file in an include closure belongs to the top-level document:
      # block file attributes such as +data=schemas.yaml+ and +imagesdir+
      # resolve against the root document directory, not the directory of an
      # included template.
      def scan_file(path, content: nil, format: nil, base_dir: nil)
        expanded = File.expand_path(path)
        root = @external_root_stack.last
        root_path = root ? root[0] : expanded
        root_dir = root ? root[1] : File.expand_path(@base_dir || File.dirname(expanded))
        @external_root_by_path[expanded] = [root_path, root_dir]
        @external_root_by_path[path] = [root_path, root_dir]
        @external_root_stack.push([root_path, root_dir])
        super
      ensure
        @external_root_stack.pop if @external_root_by_path.key?(expanded)
      end

      def extract_reference(node, document, base_dir, inherited_line)
        return unless node.is_a?(Ceradoc::CoreModel::Base)

        line = node.source_line || inherited_line
        case node
        when Ceradoc::CoreModel::Include
          add_reference('include', node.target, node, document, base_dir, line,
                        options: node.options)
        when Ceradoc::CoreModel::Embed
          add_reference('embed', node.target, node, document, base_dir, line,
                        options: node.options)
        when Ceradoc::CoreModel::Image
          add_image_reference(node, document, base_dir, line)
        when Ceradoc::CoreModel::EmbeddedContent
          add_reference('snippet', node.source, node, document, base_dir, line)
        when Ceradoc::CoreModel::LinkElement
          add_link_reference(node, document, base_dir, line)
        end
        return unless node.is_a?(Ceradoc::CoreModel::Block)

        Array(node.element_attributes).each do |attribute|
          next unless BLOCK_FILE_ATTRIBUTES.include?(attribute.name.to_s)

          add_reference('data', attribute.value, node, document,
                        root_dir_for(document), line)
        end
      end

      def add_image_reference(node, document, base_dir, line)
        raw = node.src.to_s.strip
        return if raw.empty?

        attributes = document_attributes(document)
        substituted = substitute_attributes(raw, attributes)
        target = substituted.to_s
        return if target.empty?

        if remote_target?(target)
          add_reference('image', raw, node, document, base_dir, line)
          return
        end

        resolved = resolve_image_path(target, attributes['imagesdir'],
                                      root_dir_for(document))
        add_reference('image', raw, node, document, base_dir, line,
                      resolved_path: resolved, resolved_target: target)
      end

      def add_link_reference(node, document, base_dir, line)
        raw = node.target.to_s.strip
        return if raw.empty? || raw.start_with?('#')

        add_reference('link', raw, node, document, base_dir, line)
      end

      def add_reference(kind, raw_target, node, document, base_dir, line,
                        options: nil, resolved_path: nil, resolved_target: nil)
        target = raw_target.to_s.strip
        return if target.empty?

        raw_line = line
        column = column_for(document.path, raw_line, target)
        element_path = node_path(node)

        if resolved_path.nil? && remote_target?(target)
          @references << Reference.new(
            kind: kind, target: target, source: document.path,
            line: raw_line, column: column,
            element_id: node.id, element_path: element_path,
            uri: target, media_type: ExternalReferences.media_type_for(target),
            external: true, state: Reference::STATE_UNCHECKED,
            checked: false
          )
          return
        end

        resolved = resolved_path || resolve_target_path(kind, target, base_dir,
                                                        options: options)
        error = nil
        if resolved.is_a?(Array)
          resolved, error = resolved
        end
        @references << Reference.new(
          kind: kind, target: target, source: document.path,
          line: raw_line, column: column,
          element_id: node.id, element_path: element_path,
          resolved_path: resolved,
          resolution_error: error,
          uri: resolved ? "file://#{resolved}" : nil,
          media_type: ExternalReferences.media_type_for(resolved_target || resolved || target),
          state: Reference::STATE_UNCHECKED, checked: false
        )
      end

      def resolve_target_path(kind, target, base_dir, **_options)
        expanded = File.expand_path(target, base_dir)
        if %w[include embed].include?(kind) && !@external_allow_unsafe &&
           !inside_base?(expanded, base_dir)
          return [expanded, "Unsafe include path blocked: #{expanded}"]
        end

        [expanded, nil]
      end

      def resolve_image_path(target, imagesdir, base_dir)
        return File.expand_path(target) if absolute_path?(target)

        if imagesdir.nil? || imagesdir.to_s.empty?
          File.expand_path(target, base_dir)
        else
          File.expand_path(File.join(imagesdir.to_s, target), base_dir)
        end
      end

      def inside_base?(path, base_dir)
        base = File.expand_path(base_dir)
        prefix = base.end_with?(File::SEPARATOR) ? base : "#{base}#{File::SEPARATOR}"
        path == base || path.start_with?(prefix)
      end

      def absolute_path?(path)
        path.start_with?('/') || path.match?(%r{\A[A-Za-z]:[\\/]})
      end

      def remote_target?(target)
        string = target.to_s
        return true if REMOTE_SCHEME.match?(string)
        return true if string.start_with?('//')

        false
      end

      def root_context_for(document)
        @external_root_by_path[document.path] ||
          expanded_root_context(document.path)
      end

      def expanded_root_context(path)
        return nil if path == '<memory>'

        @external_root_by_path[File.expand_path(path)]
      end

      def root_dir_for(document)
        context = root_context_for(document)
        context ? context[1] : (@external_root_base_dir || Dir.pwd)
      end

      def root_document_for(document)
        context = root_context_for(document)
        root_path = context ? context[0] : document.path
        @documents[root_path] || document
      end

      def document_attributes(document)
        root = root_document_for(document)
        core = root.core
        return {} unless core.is_a?(Ceradoc::CoreModel::StructuralElement)

        metadata = core.attributes
        return {} unless metadata.is_a?(Ceradoc::CoreModel::Metadata)

        Array(metadata.entries).each_with_object({}) do |entry, attrs|
          attrs[entry.key] = entry.value if entry.key
        end
      end

      def substitute_attributes(text, attributes)
        return text if attributes.empty?

        result = text.gsub(/\{([A-Za-z0-9_\-]+)\}/) do |match|
          attributes.fetch(Regexp.last_match(1), match)
        end
        result.match?(/\{[A-Za-z0-9_\-]+\}/) ? text : result
      end

      def column_for(path, line, target)
        return nil if line.nil? || path.nil? || path == '<memory>'

        lines = (@external_source_lines[path] ||= source_lines(path))
        text = lines[line - 1]
        return nil unless text

        index = text.index(target.to_s)
        index ? index + 1 : nil
      end

      def source_lines(path)
        File.file?(path) ? File.readlines(path, chomp: true) : []
      rescue StandardError
        []
      end

      def node_path(node)
        id_part = node.id.to_s.empty? ? '' : "##{node.id}"
        "#{node.class.name.split('::').last}#{id_part}"
      end
    end
  end
end
