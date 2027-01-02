# frozen_string_literal: true

module Ceradoc
  module Mirror
    module ReverseBuilder
      class Document < Base
        def build(node)
          attrs = node.attrs
          nodes = Array(node.content)
          annotation_sections = nodes.select { |child| child.is_a?(Node::AnnotationSection) }
          children = nodes.reject { |child| child.is_a?(Node::AnnotationSection) }
          document = CoreModel::DocumentElement.new(
            title: attrs&.title,
            id: attrs&.id,
            attributes: CoreModel::Metadata.new(
              entries: Array(attrs&.entries).map do |entry|
                CoreModel::MetadataEntry.new(key: entry.key, value: entry.value)
              end
            ),
            children: context.build_content_nodes(children)
          )
          apply_annotations(document, annotation_sections)
          document
        end

        private

        def apply_annotations(document, sections)
          annotations = []
          descriptors = []
          sections.each do |section_node|
            section = section_node.attrs
            entries = Array(section_node.content).select { |child| child.is_a?(Node::Annotation) }
            extra_params = annotation_param_pairs(section&.extra_params)
            descriptors << CoreModel::AnnotationSection.new(
              name: section&.name,
              contributor: section&.contributor,
              role: section&.role,
              dynasty: section&.dynasty,
              era: section&.era,
              era_code: section&.era_code,
              era_year: section&.era_year,
              iso: section&.iso,
              nature: section&.nature,
              extra_params: extra_params,
              entry_count: entries.length
            )
            entries.each do |entry_node|
              entry = entry_node.attrs
              annotations << CoreModel::AnnotationSpan.new(
                section_name: section&.name,
                target: entry&.target,
                kind: entry&.kind,
                marker_id: entry&.marker_id,
                params: annotation_param_pairs(entry&.params),
                extra_params: annotation_param_pairs(section&.extra_params),
                headword: entry&.headword,
                value: entry&.value,
                contributor: section&.contributor,
                role: section&.role,
                dynasty: section&.dynasty,
                era: section&.era,
                era_code: section&.era_code,
                era_year: section&.era_year,
                iso: section&.iso,
                nature: section&.nature
              )
            end
          end
          document.annotations = annotations unless annotations.empty?
          document.annotation_sections = descriptors unless descriptors.empty?
        end

        def annotation_param_pairs(params)
          Array(params).map do |param|
            CoreModel::AnnotationParam.new(key: param.key, value: param.value)
          end
        end
      end
    end
  end
end
