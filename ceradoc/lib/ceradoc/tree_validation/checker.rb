# frozen_string_literal: true

module Ceradoc
  module TreeValidation
    # Walks a CoreModel document, runs the built-in structural and reference
    # checks, and invokes registered profile validators.
    class Checker
      XREF_MACRO_PATTERN = /(?<![\\\w])xref:([^\[\]\s]+)\[([^\]\n]*)\]/

      def initialize(profiles: [], source: nil, source_text: nil, registry: nil)
        @profiles = Array(profiles)
        @source = source
        @source_lines = load_source_lines(source, source_text)
        @registry = registry
        @diagnostics = []
        @anchors = {}
        @xrefs = []
        @seen = {}.compare_by_identity
      end

      def call(document)
        unless document.is_a?(Ceradoc::CoreModel::Base)
          return report([
            Diagnostic.new(
              code: 'invalid_document', severity: Diagnostic::SEVERITY_ERROR,
              message: 'validation target is not a CoreModel document',
              source: @source
            )
          ])
        end

        walk(document, [], nil)
        check_xrefs
        run_profiles(document)
        report(@diagnostics)
      rescue StandardError => e
        report([
          Diagnostic.new(
            code: 'validation_error', severity: Diagnostic::SEVERITY_ERROR,
            message: "#{e.class}: #{e.message}", source: @source
          )
        ])
      end

      private

      def load_source_lines(source, source_text)
        return source_text.lines(chomp: true) if source_text
        return File.readlines(source, chomp: true) if source && File.file?(source)

        []
      rescue StandardError
        []
      end

      def walk(node, parent_path, inherited_line)
        return unless node.is_a?(Ceradoc::CoreModel::Base)
        return if @seen[node]

        @seen[node] = true
        line = node.source_line || inherited_line
        path_parts = parent_path + [node_label(node)]
        path = path_parts.join(' > ')
        register_id(node, path, line)
        collect_xrefs(node, path, line)
        check_node_shape(node, path, line)
        walk_attributes(node, path_parts, line)
      end

      def walk_attributes(node, path_parts, line)
        node.class.attributes.each_key do |name|
          next if %i[type id title source_line metadata_entries edges].include?(name)

          value = node.public_send(name)
          case value
          when Ceradoc::CoreModel::Base
            walk(value, path_parts, line)
          when Array
            value.each do |item|
              walk(item, path_parts, line) if item.is_a?(Ceradoc::CoreModel::Base)
            end
          end
        end
      end

      def node_label(node)
        label = node.class.name.split('::').last.to_s
        id = node.id.to_s
        id.empty? ? label : "#{label}##{id}"
      end

      def register_id(node, path, line)
        id = node.id.to_s.strip
        register_anchor(id, node, path, line) unless id.empty?
        return unless node.is_a?(Ceradoc::CoreModel::BibliographyEntry)

        anchor = node.anchor_name.to_s.strip
        register_anchor(anchor, node, path, line) unless anchor.empty?
      end

      def register_anchor(raw, node, path, line)
        name = normalize_anchor(raw)
        return if name.empty?

        first = @anchors[name]
        if first
          add_diagnostic(
            code: 'duplicate_id',
            message: "duplicate id #{name.inspect} (first defined at #{first[:path]})",
            element_id: name, path: path, line: line,
            column: find_column(line, ["[[#{name}]]", "[##{name}]", name])
          )
        else
          @anchors[name] = { path: path, line: line, node: node }
        end
      end

      def normalize_anchor(raw)
        raw.to_s.strip.split(',', 2).first.to_s.strip
      end

      def collect_xrefs(node, path, line)
        case node
        when Ceradoc::CoreModel::CrossReferenceElement
          target = node.target.to_s.strip
          unless target.empty?
            @xrefs << { target: target, path: path, line: line, node: node }
          end
        when Ceradoc::CoreModel::TextContent
          text = node.text.to_s
          return unless text.include?('xref:')

          text.scan(XREF_MACRO_PATTERN) do |target, _label|
            target = target.to_s.strip
            unless target.empty?
              @xrefs << { target: target, path: path, line: line, node: node }
            end
          end
        end
      end

      def check_node_shape(node, path, line)
        case node
        when Ceradoc::CoreModel::SectionElement
          if node.title.to_s.strip.empty?
            add_diagnostic(
              code: 'empty_section_title',
              message: 'section has an empty title',
              element_id: node.id, path: path, line: line,
              column: find_column(line, [/^\s*=+/, '='])
            )
          end
          level = node.level
          if level.is_a?(Integer) && level < 1
            add_diagnostic(
              code: 'invalid_section_level',
              message: "section level must be positive (got #{level})",
              element_id: node.id, path: path, line: line,
              severity: Diagnostic::SEVERITY_WARNING
            )
          end
        when Ceradoc::CoreModel::DocumentElement
          if node.title.to_s.strip.empty?
            add_diagnostic(
              code: 'missing_title',
              message: 'document has no title',
              element_id: node.id, path: path, line: line,
              severity: Diagnostic::SEVERITY_WARNING
            )
          end
        when Ceradoc::CoreModel::Table
          if Array(node.rows).empty?
            add_diagnostic(
              code: 'empty_table',
              message: 'table has no rows',
              element_id: node.id, path: path, line: line,
              severity: Diagnostic::SEVERITY_WARNING
            )
          end
        end
      end

      def check_xrefs
        @xrefs.each do |xref|
          name = local_xref_name(xref[:target])
          next if name.nil? || name.empty?
          next if anchor_defined?(name)

          add_diagnostic(
            code: 'unresolved_xref',
            message: "unresolved cross-reference: no anchor #{name.inspect} in the document",
            element_id: xref[:node].id, path: xref[:path], line: xref[:line],
            column: find_column(xref[:line],
                                ["<<#{xref[:target]}>>", "xref:#{xref[:target]}",
                                 xref[:target]])
          )
        end
      end

      def local_xref_name(raw)
        target = raw.to_s.strip
        return nil if target.empty? || target.match?(/\A[a-z][a-z0-9+.-]*:/i)

        if target.start_with?('#')
          target[1..]
        elsif target.include?('#')
          doc_part, anchor = target.split('#', 2)
          doc_part.empty? ? anchor : nil
        else
          target
        end
      end

      def anchor_defined?(name)
        candidates = [name]
        match = /\A\[(.+)\]\z/.match(name.to_s)
        candidates << match[1] if match
        candidates.any? do |candidate|
          @anchors.key?(candidate) ||
            (candidate.include?(',') &&
             @anchors.key?(candidate.split(',', 2).first.to_s.strip))
        end
      end

      def run_profiles(document)
        @profiles.each do |profile|
          entry = resolve_profile(profile)
          if entry.nil?
            add_diagnostic(
              code: 'unknown_profile',
              message: "unknown validation profile #{profile.inspect}",
              severity: Diagnostic::SEVERITY_WARNING
            )
            next
          end
          run_profile(entry, document)
        end
      end

      def resolve_profile(profile)
        case profile
        when Symbol, String
          @registry&.fetch(profile)
        else
          ProfileRegistry::Entry.new(
            key: profile.class.name, validator: profile,
            name: profile.class.name
          )
        end
      end

      def run_profile(entry, document)
        diagnostics = begin
          normalize_profile_result(entry.validator.call(document))
        rescue StandardError => e
          [
            Diagnostic.new(
              code: 'profile_error', severity: Diagnostic::SEVERITY_ERROR,
              message: "validation profile #{entry.name} failed: #{e.class}: #{e.message}",
              source: @source
            )
          ]
        end
        diagnostics.each { |diagnostic| add_diagnostic_object(diagnostic) }
      end

      def normalize_profile_result(result)
        case result
        when nil then []
        when Diagnostic then [result]
        when Array then result.flatten.compact
        else
          raise ArgumentError,
                "profile returned #{result.class}; expected Diagnostic or Array"
        end
      end

      def add_diagnostic_object(diagnostic)
        return unless diagnostic.is_a?(Diagnostic)

        diagnostic.source ||= @source
        @diagnostics << diagnostic
      end

      def add_diagnostic(code:, message:, severity: Diagnostic::SEVERITY_ERROR,
                         element_id: nil, path: nil, line: nil, column: nil,
                         repair: nil)
        @diagnostics << Diagnostic.new(
          code: code, severity: severity, message: message,
          element_id: element_id, path: path, source: @source,
          line: line, column: column, repair: repair
        )
      end

      def find_column(line, patterns)
        return nil if line.nil?

        text = @source_lines[line - 1]
        return nil unless text

        Array(patterns).each do |pattern|
          index = text.index(pattern)
          return index + 1 if index
        end
        nil
      end

      def report(diagnostics)
        Report.new(diagnostics: diagnostics)
      end
    end
  end
end
