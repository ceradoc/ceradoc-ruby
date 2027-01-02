# frozen_string_literal: true

module Ceradoc
  module Cham
    # Format-level CHAM validation (parsing-model validity), separate from
    # document-class business requirements. Returns the typed
    # diagnostic currency with source line/column locations.
    class Validator
      ROLES = %w[author editor annotator translator commentator].freeze
      NATURES = %w[
        zhuan gu zhu zhangju jian jijie jizhu shu zhengyi yinyi kaozheng pingdian
        commentary translation annotation exegesis notes
      ].freeze

      def self.validate(document)
        new.validate(document)
      end

      def validate(document)
        diagnostics = Array(document.diagnostics).dup
        validate_frontmatter(document, diagnostics)
        validate_markers(document, diagnostics)
        validate_annotations(document, diagnostics)
        diagnostics
      end

      private

      def diagnostic(code, message, document, line: nil, column: nil, severity: 'error')
        Ceradoc::Lint::Diagnostic.new(
          code: code, anchor: document.frontmatter&.id || 'cham',
          line: line, column: column, severity: severity, message: message
        )
      end

      def validate_frontmatter(document, diagnostics)
        meta = document.frontmatter
        if meta.nil? || meta.type.to_s.empty?
          diagnostics << diagnostic('CHAM001', 'missing CHAM frontmatter', document)
          return
        end

        case meta.type
        when 'primary'
          diagnostics << diagnostic('CHAM001', 'primary CHAM frontmatter missing title', document) if meta.title.to_s.empty?
          diagnostics << diagnostic('CHAM001', 'primary CHAM frontmatter missing id', document) if meta.id.to_s.empty?
          diagnostics << diagnostic('CHAM002', "unknown CHAM genre #{meta.genre.inspect}", document, severity: 'warning') if meta.genre && !%w[poetry prose mixed drama].include?(meta.genre)
          Array(meta.contributors).each do |contributor|
            diagnostics << diagnostic('CHAM002', "unknown contributor role #{contributor.role.inspect}", document, severity: 'warning') if contributor.role && !ROLES.include?(contributor.role)
          end
        when 'secondary'
          diagnostics << diagnostic('CHAM001', 'secondary CHAM frontmatter missing base', document) if meta.base.to_s.empty?
          diagnostics << diagnostic('CHAM002', 'secondary CHAM frontmatter missing contributor', document, severity: 'warning') if meta.contributor.to_s.empty?
          diagnostics << diagnostic('CHAM002', 'secondary CHAM frontmatter missing role', document, severity: 'warning') if meta.role.to_s.empty?
          validate_subordinate_role_and_nature(meta, document, diagnostics)
        when 'part'
          diagnostics << diagnostic('CHAM001', 'part CHAM frontmatter missing required field: part (positive integer)', document) unless meta.part.is_a?(Integer) && meta.part.positive?
        end
      end

      def validate_subordinate_role_and_nature(meta, document, diagnostics)
        diagnostics << diagnostic('CHAM002', "unknown contributor role #{meta.role.inspect}", document, severity: 'warning') if meta.role && !ROLES.include?(meta.role)
        return unless meta.nature && !NATURES.include?(meta.nature)

        diagnostics << diagnostic('CHAM004', "unknown annotation nature #{meta.nature.inspect}", document, severity: 'warning')
      end

      def validate_markers(document, diagnostics)
        markers = Array(document.markers)
        ids = {}
        markers.each do |marker|
          if ids[marker.id]
            diagnostics << diagnostic('CHAM003', "duplicate CHAM marker ID #{marker.id}",
                                      document, line: marker.line, column: marker.column)
          end
          ids[marker.id] = marker

          next if marker.length.to_i <= 0

          block = Array(document.text_blocks)[marker.block_index]
          next unless block

          actual = block.text.to_s[marker.offset.to_i, marker.length.to_i]
          next if marker.text.nil? || actual == marker.text

          diagnostics << diagnostic(
            'CHAM003',
            "marker #{marker.id} text mismatch: expected #{marker.text.inspect}, got #{actual.inspect}",
            document, line: marker.line, column: marker.column
          )
        end
        validate_marker_sequence(document, markers, diagnostics)
      end

      # CHAM §07 allows properly interleaved markers ({1}{2}{/1}{/2});
      # only marker ID gaps are reported, matching the reference
      # implementation's `marker-sequential` rule.
      def validate_marker_sequence(document, markers, diagnostics)
        ids = markers.map(&:id).compact.uniq.sort
        return if ids.size <= 1

        ids.each_cons(2) do |previous_id, next_id|
          next if next_id == previous_id + 1

          marker = markers.find { |m| m.id == next_id }
          diagnostics << diagnostic(
            'CHAM012',
            "Non-sequential marker numbering: #{previous_id} → #{next_id} (gap detected)",
            document, line: marker&.line, column: marker&.column, severity: 'warning'
          )
        end
      end

      def validate_annotations(document, diagnostics)
        marker_ids = Array(document.markers).map(&:id)
        Array(document.sections).each do |section|
          meta = section.meta
          if meta&.nature && !NATURES.include?(meta.nature)
            diagnostics << diagnostic('CHAM004', "unknown annotation nature #{meta.nature.inspect}",
                                      document, line: section.line, column: section.column,
                                                severity: 'warning')
          end
          Array(section.entries).each do |entry|
            if entry.target&.type == 'marker' && !marker_ids.include?(entry.target.marker_id)
              diagnostics << diagnostic(
                'CHAM005',
                "annotation references missing marker {#{entry.target.marker_id}}",
                document, line: entry.line, column: entry.column
              )
            end
            if entry.target&.type == 'range'
              begin
                Selection.resolve(document, entry.target)
              rescue SelectionError => e
                diagnostics << diagnostic(
                  e.code, e.message, document, line: entry.line, column: entry.column
                )
              end
            end
            if entry.kind.to_s.empty?
              diagnostics << diagnostic('CHAM006', 'annotation entry missing kind',
                                        document, line: entry.line, column: entry.column)
            end
          end
        end
      end
    end
  end
end
