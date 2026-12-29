# frozen_string_literal: true

module Ceradoc
  module Refs
    # Collects the integrity facts of a document set and its include
    # closure: anchor definitions, cross-references, images and include
    # edges, plus the unresolved-include findings found while resolving.
    #
    # The walk is over the parsed CoreModel, never over source text.
    # Anchors are also read from the format model where the format exposes
    # explicit element ids (the CoreModel drops an anchor on a block image
    # and synthesizes section ids, so the format model is what tells an
    # explicit `[[id]]` / `[#id]` from a generated one). `xref:target[]`
    # macros are not produced by the shared AsciiDoc grammar; they stay
    # prose text in the model and are picked up from prose text nodes.
    # Includes are resolved with the {Ceradoc::IncludeResolver} protocol
    # the CLI uses, re-rooting nested includes against the including
    # file's directory.
    class Collector
      # One anchor definition: +name+ is the id (or bibliography anchor)
      # defined at +source+:+line+. +explicit+ is true for an authored
      # `[[id]]` / `[#id]` anchor, false for a generated section id.
      AnchorDef = Struct.new(:name, :source, :line, :explicit,
                             keyword_init: true)
      # One cross-reference occurrence (a CrossReferenceElement or an
      # `xref:target[]` macro in prose).
      XrefOccurrence = Struct.new(:source, :line, :target, keyword_init: true)
      # One image occurrence (block or inline Image).
      ImageOccurrence = Struct.new(:source, :line, :src, keyword_init: true)
      # One include directive; +resolved_path+ is nil when the resolver
      # could not resolve it.
      IncludeEdge = Struct.new(:source, :line, :target, :resolved_path,
                               keyword_init: true)
      # The facts of one document: its parsed core, its anchors and
      # include edges in document order (+events+), its cross-references
      # and its images.
      Document = Struct.new(:path, :core, :events, :xrefs, :images, :anchor_keys,
                            keyword_init: true)

      # The `xref:target[text]` macro in prose text. The shared grammar
      # leaves the macro as text; escaped macros (`\xref:`) are skipped.
      XREF_MACRO_PATTERN = /(?<![\\\w])xref:([^\[\]\s]+)\[([^\]\n]*)\]/

      attr_reader :documents, :edges, :findings, :candidates

      # @param context [Ceradoc::Context]
      # @param allow_unsafe [Boolean] disable include path-traversal
      #   protection
      # @param base_dir [String, nil] base directory for root include
      #   resolution
      # @param resolver [Object, Symbol, nil] include resolver
      def initialize(context: Ceradoc.context, allow_unsafe: false,
                     base_dir: nil, resolver: nil)
        @context = context
        @base_dir = base_dir && File.expand_path(base_dir)
        @resolver = IncludeResolver.coerce(
          resolver, base_dir: @base_dir || Dir.pwd, allow_unsafe: allow_unsafe
        )
        @documents = {}
        @edges = {}
        @findings = []
        @candidates = []
        @graph = nil
        @scanning = {}
      end

      # Scan every source and its include closure.
      #
      # @param sources [String, Array<String>, SourceGraph::Graph]
      # @return [self]
      def collect(sources)
        @candidates = candidate_paths(sources)
        @candidates.each do |path|
          scan_file(path, base_dir: @base_dir || File.dirname(path))
        end
        self
      end

      private

      def candidate_paths(sources)
        if sources.is_a?(Ceradoc::SourceGraph::Graph)
          @graph = sources
          sources.nodes.map(&:path).select { |path| File.file?(path) }.uniq
        else
          Array(sources).map { |path| File.expand_path(path.to_s) }.uniq
        end
      end

      # Parse and walk one file. A file already fully scanned or currently
      # on the recursion stack is not scanned again (cycles terminate).
      def scan_file(path, content: nil, format: nil, base_dir: nil)
        return if @documents.key?(path) || @scanning.key?(path)

        @scanning[path] = true
        begin
          format = root_format(path) if format.nil? && content.nil?
          core = load_core(path, content, format)
          document = Document.new(path: path, core: core, events: [], xrefs: [],
                                  images: [], anchor_keys: {})
          @documents[path] = document
          @edges[path] = []
          explicit = format_anchors(path, content, format)
          explicit_lookup = explicit && anchor_lookup(explicit)
          walk(core) do |node, line|
            collect_node(node, document, format, base_dir || File.dirname(path),
                         line, explicit_lookup, explicit.nil?)
          end
          add_format_anchors(document, explicit) if explicit
          document.events = order_events(document.events)
          document
        ensure
          @scanning.delete(path)
        end
      end

      def root_format(path)
        source_format = @context.detect_format(path)
        unless source_format
          raise Ceradoc::UnsupportedFormatError,
                "Could not detect format for: #{path}"
        end

        source_format
      end

      # The format an included target parses as: the target extension's
      # registered format, falling back to the including document's
      # format, then AsciiDoc (matching ResolveIncludes' default).
      def included_format(path, fallback)
        detected = @context.detect_format(path)
        return detected if parseable_text_format?(detected)
        return fallback if parseable_text_format?(fallback)

        :asciidoc
      end

      def parseable_text_format?(format)
        !format.nil? && @context.parse_format?(format) &&
          !@context.binary_format?(format)
      end

      def load_core(path, content, format)
        return @graph.node(path).core if content.nil? && @graph
        return Ceradoc.parse_file(path, context: @context) if content.nil?

        Ceradoc.parse(content, format: format || :asciidoc, context: @context)
      end

      # Anchors the format model declares explicitly, as a list of
      # [raw_name, line] pairs, or nil when the format exposes no format
      # model to read them from.
      def format_anchors(path, content, format)
        format_module = @context.get_format(format)
        return nil if format_module.nil? || @context.binary_format?(format)
        return nil unless format_module.public_methods.include?(:parse)

        text = content.nil? ? File.read(path) : content
        tree = format_module.parse(text)
        return nil unless tree.is_a?(Lutaml::Model::Serializable)

        anchors = []
        walk_format(tree) do |node|
          raw = node.id.to_s
          next if raw.empty?

          line = node.class.attributes.key?(:source_line) ? node.source_line : nil
          anchors << [raw, line]
        end
        anchors
      rescue Ceradoc::Error
        nil
      end

      def walk_format(node, seen = {}.compare_by_identity, &block)
        Array(node).each do |entry|
          next unless entry.is_a?(Lutaml::Model::Serializable)
          next if seen[entry]

          seen[entry] = true
          yield entry if entry.class.attributes.key?(:id)
          entry.class.attributes.each_key do |name|
            walk_format(entry.public_send(name), seen, &block)
          end
        end
      end

      def anchor_lookup(defs)
        defs.each_with_object({}) do |(raw, line), lookup|
          name = normalize_anchor_name(raw)
          lookup[[name, line]] = true unless name.empty?
        end
      end

      def add_format_anchors(document, defs)
        defs.each do |raw, line|
          add_anchor(document, raw, line, explicit: true)
        end
      end

      # Pre-order over every CoreModel node, carrying the nearest enclosing
      # source line (text nodes themselves carry none).
      def walk(core, &)
        walk_node(core, nil, {}.compare_by_identity, &)
      end

      def walk_node(node, inherited_line, seen, &block)
        Array(node).each do |entry|
          next unless entry.is_a?(Lutaml::Model::Serializable)
          next if seen[entry]

          seen[entry] = true
          line = inherited_line
          line = entry.source_line if entry.is_a?(Ceradoc::CoreModel::Base) && entry.source_line
          yield entry, line if entry.is_a?(Ceradoc::CoreModel::Base)
          entry.class.attributes.each_key do |name|
            walk_node(entry.public_send(name), line, seen, &block)
          end
        end
      end

      def collect_node(node, document, format, base_dir, line, explicit_lookup,
                       default_explicit)
        collect_anchors(node, document, explicit_lookup, default_explicit)
        scan_xref_macros(node, document, line)
        case node
        when Ceradoc::CoreModel::CrossReferenceElement
          collect_xref(node, document)
        when Ceradoc::CoreModel::Image
          collect_image(node, document)
        when Ceradoc::CoreModel::Include
          expand_include(node, document, format, base_dir)
        end
      end

      def collect_anchors(node, document, explicit_lookup, default_explicit)
        unless node.id.nil? || node.id.to_s.empty?
          name = normalize_anchor_name(node.id)
          explicit = default_explicit ||
                     explicit_lookup.key?([name, node.source_line])
          add_anchor(document, node.id, node.source_line, explicit: explicit)
        end
        return unless node.is_a?(Ceradoc::CoreModel::BibliographyEntry)

        add_anchor(document, node.anchor_name, node.source_line, explicit: true)
      end

      def add_anchor(document, name, line, explicit:)
        normalized = normalize_anchor_name(name)
        return if normalized.empty?

        key = [normalized, line]
        existing = document.anchor_keys[key]
        if existing
          existing.explicit = true if explicit
          return
        end
        anchor = AnchorDef.new(name: normalized, source: document.path,
                               line: line, explicit: explicit)
        document.anchor_keys[key] = anchor
        document.events << anchor
      end

      # AsciiDoc anchor syntax is `[[id]]` / `[[id,reftext]]` / `[#id]`:
      # the reftext after the comma is not part of the anchor id.
      def normalize_anchor_name(name)
        name.to_s.strip.split(',', 2).first.to_s.strip
      end

      # The `xref:target[text]` form stays prose text in the shared
      # grammar; scan the prose-bearing nodes for it.
      def scan_xref_macros(node, document, line)
        text = prose_text_of(node)
        return if text.nil? || !text.include?('xref:')

        text.scan(XREF_MACRO_PATTERN) do |target, _label|
          target = target.to_s.strip
          next if target.empty?

          document.xrefs << XrefOccurrence.new(
            source: document.path,
            line: node.source_line || line,
            target: target
          )
        end
      end

      def prose_text_of(node)
        case node
        when Ceradoc::CoreModel::TextContent
          node.text
        when Ceradoc::CoreModel::InlineElement
          node.content
        else
          node.title
        end
      end

      def collect_xref(node, document)
        target = node.target.to_s.strip
        return if target.empty?

        document.xrefs << XrefOccurrence.new(source: document.path,
                                             line: node.source_line,
                                             target: target)
      end

      def collect_image(node, document)
        src = node.src.to_s.strip
        return if src.empty?

        document.images << ImageOccurrence.new(source: document.path,
                                               line: node.source_line,
                                               src: src)
      end

      def expand_include(node, document, format, base_dir)
        target = node.target.to_s.strip
        edge = IncludeEdge.new(source: document.path, line: node.source_line,
                               target: target, resolved_path: nil)
        document.events << edge
        @edges[document.path] << edge

        if target.empty?
          add_include_finding(document.path, node.source_line, target,
                              'include target is empty')
          return
        end

        content = resolve_include(node, document, target, base_dir)
        return if content.nil?

        target_path = File.expand_path(target, base_dir)
        edge.resolved_path = target_path
        scan_included(target_path, content, document, node, format)
      end

      def resolve_include(node, document, target, base_dir)
        @resolver.call(target: target, base_dir: base_dir,
                       options: node.options, context: {})
      rescue Ceradoc::IncludeNotFoundError, Ceradoc::UnsafeIncludeError,
             Ceradoc::IncludeTooLargeError => e
        add_include_finding(document.path, node.source_line, target, e.message)
        nil
      end

      def scan_included(target_path, content, document, node, format)
        unless content.is_a?(String)
          add_include_finding(document.path, node.source_line, node.target.to_s,
                              "include target not found: #{node.target}")
          return
        end

        included_format = included_format(target_path, format)
        scan_file(target_path, content: content, format: included_format,
                               base_dir: File.dirname(target_path))
      rescue Ceradoc::Error => e
        add_include_finding(document.path, node.source_line, node.target.to_s,
                            "include target could not be parsed: #{e.message}")
      end

      # Document order for anchors and includes: source line, with
      # unknown-line entries after the known ones in visit order.
      def order_events(events)
        events.each_with_index
              .sort_by { |event, index| [event.line || Float::INFINITY, index] }
              .map(&:first)
      end

      def add_include_finding(source, line, target, message)
        @findings << Finding.new(kind: 'unresolved_include', source: source,
                                 line: line, target: target, message: message)
      end
    end
  end
end
