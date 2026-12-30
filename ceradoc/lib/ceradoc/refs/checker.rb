# frozen_string_literal: true

require 'pathname'

module Ceradoc
  module Refs
    # Turns collected facts into a {Report} (#762): determines the
    # document-set roots, builds each assembled document from the include
    # graph (duplicate anchors), then resolves every cross-reference and
    # image against the assembled anchors and the set's documents.
    class Checker
      # One assembled document: the root plus its transitive includes, the
      # files in it (in first-visit order) and its anchor table (first
      # definition per name).
      Assembly = Struct.new(:root, :files, :anchors, keyword_init: true)

      # @param context [Ceradoc::Context]
      # @param allow_unsafe [Boolean]
      # @param base_dir [String, nil]
      # @param resolver [Object, Symbol, nil]
      def initialize(context: Ceradoc.context, allow_unsafe: false,
                     base_dir: nil, resolver: nil)
        @collector = Collector.new(context: context, allow_unsafe: allow_unsafe,
                                   base_dir: base_dir, resolver: resolver)
      end

      # @param sources [String, Array<String>, SourceGraph::Graph]
      # @return [Report]
      def check(sources)
        @collector.collect(sources)
        @documents = @collector.documents
        @edges = @collector.edges
        @findings = @collector.findings.dup
        @assemblies = assembly_roots.map { |root| build_assembly(root) }
        @anchor_index = build_anchor_index
        evaluate_assemblies
        build_report
      end

      private

      # The set's roots: given documents that are not themselves included
      # (transitively) by another given document. A document included by a
      # root is checked in that root's assembly, with the root's base
      # directory and anchor namespace.
      def assembly_roots
        candidates = @collector.candidates.select { |path| @documents.key?(path) }
        included_by_other = {}
        candidates.each do |candidate|
          transitive_includes(candidate).each do |target|
            included_by_other[target] = true unless target == candidate
          end
        end
        roots = candidates.reject { |candidate| included_by_other[candidate] }
        roots.empty? ? candidates : roots
      end

      def transitive_includes(path, seen = nil)
        seen ||= { path => true }
        result = []
        Array(@edges[path]).each do |edge|
          target = edge.resolved_path
          next if target.nil? || seen[target] || !@documents.key?(target)

          seen[target] = true
          result << target
          result.concat(transitive_includes(target, seen))
        end
        result
      end

      # Walk an assembled document in source order: anchors and include
      # directives are interleaved exactly as authored, the included
      # document's events spliced at the include directive. Duplicate
      # anchors are reported for every definition after the first.
      def build_assembly(root)
        anchors = {}
        files = []
        visit = lambda do |path, stack|
          return if stack.include?(path)

          doc = @documents[path]
          return unless doc

          files << path unless files.include?(path)
          doc.events.each do |event|
            case event
            when Collector::AnchorDef
              record_anchor(anchors, event)
            when Collector::IncludeEdge
              target = event.resolved_path
              next unless target && @documents.key?(target)

              visit.call(target, stack + [path])
            end
          end
        end
        visit.call(root, [])
        Assembly.new(root: root, files: files, anchors: anchors)
      end

      def record_anchor(anchors, event)
        first = anchors[event.name]
        if first.nil?
          anchors[event.name] = event
        elsif event.explicit || first.explicit
          @findings << Finding.new(
            kind: 'duplicate_anchor', source: event.source, line: event.line,
            target: event.name, message: duplicate_message(event.name, first, event)
          )
        end
      end

      def duplicate_message(name, first, event)
        if first.source == event.source && first.line == event.line
          "duplicate anchor #{name.inspect}: #{first.source} is included more than once"
        else
          "duplicate anchor #{name.inspect} (first defined at #{location(first)})"
        end
      end

      def location(entry)
        entry.line ? "#{entry.source}:#{entry.line}" : entry.source.to_s
      end

      # Every anchor visible from a file: the anchors of every assembly
      # the file participates in (its own root's assembly, plus any root
      # that includes it).
      def build_anchor_index
        index = {}
        @assemblies.each do |assembly|
          assembly.files.each do |file|
            bucket = (index[file] ||= {})
            assembly.anchors.each_key { |name| bucket[name] = true }
          end
        end
        @documents.each do |path, doc|
          bucket = (index[path] ||= {})
          doc.events.each do |event|
            bucket[event.name] = true if event.is_a?(Collector::AnchorDef)
          end
        end
        index
      end

      def evaluate_assemblies
        covered = {}
        @assemblies.each do |assembly|
          root_dir = File.dirname(assembly.root)
          root_attributes = attributes_of(assembly.root)
          assembly.files.each do |file|
            covered[file] = true
            doc = @documents[file]
            next unless doc

            doc.xrefs.each { |xref| check_xref(assembly, file, xref) }
            doc.images.each do |image|
              check_image(file, image, root_dir, root_attributes)
            end
          end
        end

        @documents.each do |path, doc|
          next if covered[path]

          assembly = single_assembly(path)
          root_dir = File.dirname(path)
          root_attributes = attributes_of(path)
          doc.xrefs.each { |xref| check_xref(assembly, path, xref) }
          doc.images.each { |image| check_image(path, image, root_dir, root_attributes) }
        end
      end

      def single_assembly(path)
        anchors = {}
        @documents[path].events.each do |event|
          anchors[event.name] = event if event.is_a?(Collector::AnchorDef)
        end
        Assembly.new(root: path, files: [path], anchors: anchors)
      end

      # ---- cross-references ----

      def check_xref(assembly, file, xref)
        raw = xref.target.to_s.strip
        return if raw.empty? || external_reference?(raw)

        doc_part, anchor_part = split_target(raw)
        if doc_part.nil?
          return if anchor_defined?(assembly.anchors, raw)
          return if document_candidates(raw, file).any?

          add_xref_finding(xref, raw,
                           "unresolved cross-reference: no anchor #{raw.inspect} " \
                           'in the document set')
        elsif doc_part.empty?
          return if anchor_defined?(assembly.anchors, anchor_part)

          add_xref_finding(xref, raw,
                           "unresolved cross-reference: no anchor #{anchor_part.inspect} " \
                           'in the document set')
        else
          check_interdoc_xref(file, xref, raw, doc_part, anchor_part)
        end
      end

      def check_interdoc_xref(file, xref, raw, doc_part, anchor_part)
        candidates = document_candidates(doc_part, file)
        if candidates.empty?
          add_xref_finding(xref, raw,
                           "unresolved cross-reference: document #{doc_part.inspect} " \
                           'not found in the document set')
          return
        end
        return if anchor_part.nil? || anchor_part.empty?
        return if candidates.any? { |candidate| anchor_in_file?(candidate, anchor_part) }

        add_xref_finding(xref, raw,
                         "unresolved cross-reference: no anchor #{anchor_part.inspect} " \
                         "in document #{doc_part.inspect}")
      end

      def split_target(raw)
        return ['', raw[1..]] if raw.start_with?('#')
        return [nil, nil] unless raw.include?('#')

        raw.split('#', 2)
      end

      def anchor_defined?(anchors, name)
        return false if name.nil?

        candidates = [name]
        inner = bracketed_name(name)
        candidates << inner if inner
        candidates.any? do |candidate|
          anchors.key?(candidate) ||
            (candidate.include?(',') &&
             anchors.key?(candidate.split(',', 2).first.to_s.strip))
        end
      end

      # `<<[bib1]>>` names a bibliography anchor by its bracketed form.
      def bracketed_name(name)
        match = /\A\[(.+)\]\z/.match(name.to_s)
        match && match[1]
      end

      def anchor_in_file?(file, anchor)
        anchor_defined?(@anchor_index[file] || {}, anchor)
      end

      # Documents the doc part of a cross-document reference may name:
      # exact path relative to the referring document, then relative path
      # (with or without its extension), then—for a bare name—its basename
      # or basename without extension, in that order.
      def document_candidates(doc_part, from_file)
        part = doc_part.to_s
        return [] if part.empty?

        keys = @documents.keys
        from_dir = File.dirname(from_file)
        expanded = File.expand_path(part, from_dir)
        exact = keys.select { |key| key == expanded }
        return exact unless exact.empty?

        normalized = normalize_relative(part)
        relative = keys.select do |key|
          relative_path(key, from_dir) == normalized
        end
        return relative unless relative.empty?

        relative_stem = keys.select do |key|
          strip_extension(relative_path(key, from_dir)) == normalized
        end
        return relative_stem unless relative_stem.empty?
        return [] if normalized.include?('/')

        basename = keys.select { |key| File.basename(key) == part }
        return basename unless basename.empty?

        keys.select { |key| File.basename(key, File.extname(key)) == part }
      end

      def strip_extension(path)
        path.delete_suffix(File.extname(path))
      end

      def relative_path(path, base_dir)
        Pathname.new(path).relative_path_from(Pathname.new(base_dir)).to_s
      rescue ArgumentError
        path
      end

      def normalize_relative(part)
        part.start_with?('./') ? part[2..] : part
      end

      def add_xref_finding(xref, target, message)
        @findings << Finding.new(kind: 'unresolved_xref', source: xref.source,
                                 line: xref.line, target: target,
                                 message: message)
      end

      # ---- images ----

      def check_image(file, image, root_dir, root_attributes)
        src = image.src.to_s.strip
        return if src.empty? || external_reference?(src)

        attributes = merged_attributes(file, root_attributes)
        resolved_src = substitute_attributes(src, attributes)
        return if resolved_src.nil? || resolved_src.empty?
        return if external_reference?(resolved_src)

        target = resolve_image_path(resolved_src, attributes['imagesdir'], root_dir)
        return if target.nil? || File.file?(target)

        @findings << Finding.new(kind: 'missing_image', source: image.source,
                                 line: image.line, target: src,
                                 message: "image not found: #{src}")
      end

      def resolve_image_path(src, imagesdir, root_dir)
        return File.expand_path(src) if absolute_path?(src)

        if imagesdir.nil? || imagesdir.to_s.empty?
          File.expand_path(src, root_dir)
        elsif external_reference?(imagesdir)
          nil
        else
          File.expand_path(File.join(imagesdir.to_s, src), root_dir)
        end
      end

      def absolute_path?(path)
        path.start_with?('/') || path.match?(%r{\A[A-Za-z]:[\\/]})
      end

      def attributes_of(path)
        core = @documents[path]&.core
        return {} unless core.is_a?(Ceradoc::CoreModel::StructuralElement)

        metadata = core.attributes
        return {} unless metadata.is_a?(Ceradoc::CoreModel::Metadata)

        Array(metadata.entries).each_with_object({}) do |entry, attrs|
          attrs[entry.key] = entry.value if entry.key
        end
      end

      def merged_attributes(file, root_attributes)
        own = attributes_of(file)
        own.empty? ? root_attributes : root_attributes.merge(own)
      end

      # Substitute attribute references ({imagesdir}, ...) from the
      # document attributes; nil when an attribute stays unresolved.
      def substitute_attributes(text, attributes)
        result = text.gsub(/\{([A-Za-z0-9_\-]+)\}/) do |match|
          attributes.fetch(::Regexp.last_match(1), match)
        end
        result.match?(/\{[A-Za-z0-9_\-]+\}/) ? nil : result
      end

      def external_reference?(target)
        string = target.to_s
        return true if Ceradoc::Reference::Address::Url.matches?(string)
        return true if string.start_with?('//')

        string.match?(/\A(?:mailto|data|file):/i)
      end

      # ---- report ----

      def build_report
        unique = {}
        @findings.each do |finding|
          unique[[finding.kind, finding.source, finding.line, finding.target]] ||= finding
        end
        ordered = unique.values.sort_by do |finding|
          [finding.source.to_s, finding.line || 0, finding.kind.to_s,
           finding.target.to_s]
        end
        Report.new(findings: ordered)
      end
    end
  end
end
