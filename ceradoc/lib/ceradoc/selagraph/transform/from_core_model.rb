# frozen_string_literal: true

module Ceradoc
  module Selagraph
    module Transform
      # CoreModel -> Selagraph format model.
      #
      # The inverse of {ToCoreModel}: a CoreModel class picks its Selagraph
      # node here, and the semantic data {ToCoreModel} attached — a section's
      # `type:` attribute, a review annotation's arguments, the metadata keys
      # a metadata block flattened into — is read back off the typed
      # attributes rather than sniffed out of prose.
      class FromCoreModel
        TYPED_NODE_KEY = 'selagraph.typed_node'

        class << self
          def transform(core_model)
            new.transform(core_model)
          end
        end

        def transform(core_model)
          return Array(core_model).map { |node| transform(node) } if core_model.is_a?(Array)

          document = Model::Document.new(blocks: [])
          if core_model.is_a?(CoreModel::DocumentElement)
            shebang = core_model.attributes.is_a?(CoreModel::Metadata) &&
                      core_model.attributes['selagraph.shebang']
            document.shebang = Model::Shebang.new(text: shebang) if shebang
            document.blocks = frame_and_children(core_model)
          else
            document.blocks = convert_all([core_model])
          end
          document
        end

        private

        def frame_and_children(document_element)
          nodes = []
          nodes.concat(frame_nodes(document_element))
          nodes << title_section(document_element) unless document_element.title.to_s.empty?
          nodes.concat(convert_all(Array(document_element.children)))
          nodes
        end

        def title_section(document_element)
          Model::Section.new(level: 0, blocks: []).tap { |section| section.title = document_element.title }
        end

        # The document frame {ToCoreModel} flattened into CoreModel metadata
        # and element attributes, rebuilt in source order.
        def frame_nodes(document_element)
          nodes = []
          use_from = {}
          Array(document_element.element_attributes).each do |attribute|
            name = attribute.name.to_s
            if name == 'use'
              nodes << Model::ModuleImport.new(name: attribute.value)
            elsif name.start_with?('use.from.')
              use_from[name.delete_prefix('use.from.')] = attribute.value
            end
          end
          nodes.each do |node|
            next unless node.is_a?(Model::ModuleImport)

            path = use_from[node.name]
            node.from = path unless path.nil?
          end
          nodes.concat(module_configs(Array(document_element.element_attributes)))
          metadata = document_element.attributes
          return nodes unless metadata.is_a?(CoreModel::Metadata)

          preamble = metadata['selagraph.preamble']
          nodes << Model::Preamble.new(directive: preamble) if preamble
          mode = metadata['selagraph.mode']
          nodes << Model::ModeDirective.new(mode: mode) if mode
          nodes.concat(metadata_blocks(metadata))
          nodes
        end

        # Group the flattened dotted metadata keys back into named blocks.
        # Keys of the form `<namespace>.meta.<path>` are a namespaced
        # metadata block; `meta.<path>` is the document-level one.
        def metadata_blocks(metadata)
          groups = Hash.new { |hash, key| hash[key] = {} }
          entries = Array(metadata.entries)
          keys = entries.map { |entry| entry.key.to_s }
          entries.each do |entry|
            key = entry.key.to_s
            next if key.start_with?('selagraph.')
            # ToCoreModel also writes the flat header alias of each
            # document-level metadata entry (`language` beside
            # `meta.language`); the `meta.` entry is the canonical one for
            # the Selagraph syntax, so skip the alias on the way back.
            next if !key.start_with?('meta.') && keys.include?("meta.#{key}")

            namespace, rest = namespace_of(entry.key)
            groups[namespace][rest] = entry.value
          end
          groups.map do |namespace, values|
            # The `meta.` segment is the block's own name, not part of an
            # entry path: strip it before rebuilding the entry tree.
            paths = values.keys.to_h { |key| [key.delete_prefix('meta.'), values[key]] }
            Model::MetadataBlock.new(namespace: namespace, entries: nest_entries(paths))
          end
        end

        def namespace_of(key)
          parts = key.split('.')
          return [nil, key] if parts.first == 'meta'

          [parts.first, parts.drop(1).join('.')]
        end

        # `config.<module>.<path>` element attributes back into module
        # configuration blocks.
        def module_configs(attributes)
          groups = Hash.new { |hash, key| hash[key] = {} }
          attributes.each do |attribute|
            next unless attribute.name.to_s.start_with?('config.')

            _, module_name, rest = attribute.name.split('.', 3)
            groups[module_name][rest] = attribute.value
          end
          groups.map do |module_name, values|
            Model::ModuleConfig.new(module_name: module_name, entries: nest_entries(values))
          end
        end

        def nest_entries(values)
          build_entries(values.keys, values, nil)
        end

        def build_entries(keys, values, strip)
          keys.map { |key| key.split('.').first }.uniq.map do |segment|
            prefix = [strip, segment].compact.join('.')
            children = keys.reject { |key| key == segment }
                           .select { |key| key.start_with?("#{segment}.") }
            Model::ConfigEntry.new(
              key: segment,
              value: values[prefix],
              entries: if children.empty?
                         []
                       else
                         build_entries(children.map { |k| k.delete_prefix("#{segment}.") },
                                       values, prefix)
                       end
            )
          end
        end

        # ---- blocks ----

        def convert_all(nodes)
          Array(nodes).flat_map do |node|
            convert_node(node).map { |rebuilt| attach_core_declarations(rebuilt, node) }
          end
        end

        # The declaration list and the field lines ToCoreModel attached as
        # element attributes come back off the typed attributes: the keys
        # the specification names are declarations, every other key is a
        # filled slot of a typed block. A section's declarations live in
        # its attribute block, a term's in its own field mapping, and a
        # pass block re-reads its own spelling.
        def attach_core_declarations(rebuilt, node)
          return rebuilt unless rebuilt.is_a?(Model::Base)
          return rebuilt unless rebuilt.attribute_exist?(:declarations)
          return rebuilt if node.is_a?(CoreModel::SectionElement) ||
                            node.is_a?(CoreModel::DocumentElement) ||
                            node.is_a?(CoreModel::Term) || node.is_a?(CoreModel::PassBlock)

          declarations, fields = declarations_and_fields(node)
          rebuilt.declarations = declarations unless declarations.empty?
          rebuilt.fields = fields if rebuilt.is_a?(Model::DelimitedBlock) && fields.any?
          block_attributes = block_attributes_for(node)
          rebuilt.block_attributes = block_attributes unless block_attributes.empty?
          rebuilt
        end

        def declarations_and_fields(node)
          declarations = []
          fields = []
          Array(node.element_attributes).each do |attribute|
            next if attribute.name == BLOCK_ATTRIBUTE_KEY

            if DeclarationList.declaration_key?(attribute.name)
              declarations << Model::Attribute.new(key: attribute.name, value: attribute.value)
            else
              fields << Model::NamedValue.new(name: attribute.name, value: attribute.value)
            end
          end
          [declarations, fields]
        end

        def block_attributes_for(node)
          Array(node.element_attributes).select { |attribute| attribute.name == BLOCK_ATTRIBUTE_KEY }
                                        .map(&:value)
        end

        # Rebuild a delimited block from its CoreModel node, keeping the raw
        # delimiter ToCoreModel carried, so a typed block's `~~~~` body and
        # a `====` localization variant come back with their own fence
        # instead of the generic one.
        def delimited_block(node, delimiter, block_attributes: [], lines: nil, blocks: [])
          Model::DelimitedBlock.new(
            delimiter: node.delimiter_type || delimiter,
            anchors: node.id ? [node.id] : [],
            title: node.title,
            block_attributes: block_attributes,
            lines: lines,
            blocks: blocks
          )
        end

        def convert_node(node)
          case node
          when CoreModel::DocumentElement then frame_and_children(node)
          when CoreModel::SectionElement then [convert_section(node)]
          when CoreModel::ParagraphBlock then [convert_paragraph(node)]
          when CoreModel::Term then [convert_term(node)]
          when CoreModel::AnnotationBlock then [convert_annotation(node)]
          when CoreModel::CommentLine then [Model::CommentLine.new(text: node.text)]
          when CoreModel::CommentBlock then [Model::CommentBlock.new(lines: node.content.to_s.split("\n"))]
          when CoreModel::Include then [convert_include(node)]
          when CoreModel::Image
            [Model::Image.new(target: node.src, attributes: node.alt, title: node.caption,
                              anchors: node.id ? [node.id] : [])]
          when CoreModel::Table then [convert_table(node)]
          when CoreModel::ListBlock then [convert_list(node)]
          when CoreModel::Bibliography then [convert_bibliography(node)]
          when CoreModel::DefinitionList then convert_definition_list(node)
          when CoreModel::TypedBlock then [convert_typed_block(node)]
          when CoreModel::SourceBlock
            [delimited_block(node, '--',
                             block_attributes: ["source,#{node.language}".delete_suffix(',')],
                             lines: node.content.to_s.split("\n"))]
          when CoreModel::StemBlock
            [delimited_block(node, '++++', block_attributes: ['stem'],
                                           lines: node.content.to_s.split("\n"))]
          when CoreModel::QuoteBlock
            [delimited_block(node, '_____', block_attributes: ['quote'],
                                            lines: node.content.to_s.split("\n"))]
          when CoreModel::LiteralBlock
            [delimited_block(node, '----', lines: node.content.to_s.split("\n"))]
          when CoreModel::ListingBlock, CoreModel::OpenBlock,
               CoreModel::ExampleBlock, CoreModel::SidebarBlock, CoreModel::VerseBlock
            [delimited_block(node, '~~~~', blocks: convert_all(Array(node.children)))]
          when CoreModel::PassBlock then reparsed(node.content)
          when CoreModel::StructuralElement then convert_all(Array(node.children))
          when CoreModel::Block then convert_all(Array(node.children))
          else
            []
          end
        end

        # A PassBlock carries Selagraph source spelling; read it back through
        # the parser so the node returns with its own class instead of a
        # format-specific discriminator string.
        def reparsed(content)
          return [] if content.to_s.strip.empty?

          Array(Ceradoc::Selagraph.parse(content.to_s).blocks)
        end

        def convert_section(node)
          attributes = Array(node.element_attributes).reject do |attribute|
            attribute.name == BLOCK_ATTRIBUTE_KEY
          end
          section = Model::Section.new(level: node.level, blocks: [],
                                       anchors: node.id ? [node.id] : [],
                                       block_attributes: block_attributes_for(node))
          section.title = node.title
          section.attributes = attributes.map do |attribute|
            Model::Attribute.new(key: attribute.name, value: attribute.value)
          end
          section.blocks = convert_all(Array(node.children))
          section
        end

        def convert_include(node)
          alias_attr = Array(node.element_attributes).find do |attribute|
            attribute.name.to_s == 'as'
          end
          Model::Include.new(target: node.target, alias_name: alias_attr&.value)
        end

        def convert_paragraph(node)
          inlines = convert_inlines(node.children)
          # A format whose paragraph carries only flat text leaves no inline
          # nodes; the text still has to survive the conversion.
          inlines = [Model::Text.new(text: node.content.to_s)] if inlines.empty? && !node.content.to_s.empty?
          text = inline_text(inlines)
          Model::Paragraph.new(lines: text.split("\n"), inlines: inlines,
                               anchors: node.id ? [node.id] : [], title: node.title)
        end

        def convert_term(node)
          fields = Array(node.element_attributes).map do |attribute|
            Model::NamedValue.new(name: attribute.name, value: attribute.value)
          end
          Model::Term.new(
            anchor: node.id,
            text: node.text,
            alternatives: Array(node.element_attributes)
                                  .select { |attribute| attribute.name == 'alt' }
                                  .flat_map { |attribute| attribute.value.to_s.split(',') }
                                  .map(&:strip),
            domain: field_value(fields, 'domain'),
            deprecated: field_value(fields, 'deprecated'),
            definition: node.definition,
            example: field_value(fields, 'example'),
            language: node.lang,
            source: node.source,
            fields: fields,
            block_attributes: block_attributes_for(node),
            body: convert_all(Array(node.children))
          )
        end

        def convert_annotation(node)
          return convert_review(node) if node.annotation_type == 'review'

          text = node.content.to_s
          Model::Admonition.new(admonition_type: (node.annotation_type || 'note').upcase, text: text,
                                inlines: convert_inlines(node.children))
        end

        def convert_review(node)
          arguments = Array(node.element_attributes).map do |attribute|
            Model::Argument.new(name: attribute.name, value: attribute.value)
          end
          Model::ReviewAnnotation.new(arguments: arguments,
                                      body: convert_all(Array(node.children)))
        end

        def convert_table(node)
          Model::Table.new(
            anchors: node.id ? [node.id] : [],
            title: node.title,
            rows: Array(node.rows).map do |row|
              Model::TableRow.new(
                cells: Array(row.cells).map do |cell|
                  Model::TableCell.new(format: cell_format(cell), text: cell.content.to_s,
                                       inlines: convert_inlines(cell.children))
                end
              )
            end
          )
        end

        def cell_format(cell)
          TableCellFormat.render(
            colspan: cell.colspan,
            rowspan: cell.rowspan,
            alignment: cell.alignment,
            vertical_alignment: cell.vertical_alignment,
            style: cell.style,
            header: cell.header
          )
        end

        def convert_list(node)
          Model::List.new(
            ordered: node.marker_type == 'ordered',
            anchors: node.id ? [node.id] : [],
            title: node.title,
            items: Array(node.items).map do |item|
              inlines = convert_inlines(item.children)
              inlines = [Model::Text.new(text: item.content.to_s)] if inlines.empty? && !item.content.to_s.empty?
              Model::ListItem.new(marker: item.marker, lines: inline_text(inlines).split("\n"),
                                  inlines: inlines)
            end
          )
        end

        def convert_bibliography(node)
          Model::Bibliography.new(
            anchors: node.id ? [node.id] : [],
            title: node.title,
            entries: Array(node.entries).map do |entry|
              Model::BibliographyEntry.new(anchor_name: entry.anchor_name,
                                           document_id: entry.document_id,
                                           ref_text: entry.ref_text)
            end
          )
        end

        def convert_definition(item)
          Model::Definition.new(term: item.term.to_s, definition: Array(item.definitions).first.to_s)
        end

        # A Selagraph definition line is one item; the CoreModel list's
        # block-header id/title belongs to that definition on the way back.
        def convert_definition_list(node)
          Array(node.items).each_with_index.map do |item, index|
            definition = convert_definition(item)
            next definition unless index.zero?

            definition.anchors = node.id ? [node.id] : []
            definition.title = node.title
            definition
          end
        end

        # ---- typed blocks and typed nodes (edition 5) ----

        def convert_typed_block(node)
          Model::TypedBlock.new(
            type_name: node.type_name,
            entries: Array(node.entries).map { |entry| convert_typed_entry(entry) },
            body: Array(node.body).map do |item|
              case item
              when CoreModel::TypedBlock then convert_typed_block(item)
              when CoreModel::TypedLine then Model::Text.new(text: item.text.to_s)
              else Model::Text.new(text: inline_text(convert_inlines(Array(item.children))))
              end
            end
          )
        end

        def convert_typed_entry(entry)
          Model::ConfigEntry.new(
            key: entry.key,
            value: entry.value,
            map_value: entry.map_value ? true : nil,
            entries: Array(entry.entries).map { |child| convert_typed_entry(child) }
          )
        end

        # The `[type_name, fields]` an edition 5 typed node attached to its
        # semantic CoreModel element, or nil for an ordinary element.
        def typed_marker(node)
          attributes = Array(node.element_attributes)
          marker = attributes.find { |attribute| attribute.name == TYPED_NODE_KEY }
          return nil unless marker

          fields = attributes.reject { |attribute| attribute.name == TYPED_NODE_KEY }.map do |attribute|
            Model::NamedValue.new(name: attribute.name, value: attribute.value)
          end
          [marker.value, fields]
        end

        def with_field(fields, name, value)
          return fields if value.nil? || value.to_s.empty?
          return fields if Array(fields).any? { |field| field.name == name }

          Array(fields) + [Model::NamedValue.new(name: name, value: value)]
        end

        def convert_footnote_element(node)
          marker = typed_marker(node)
          return [Model::Footnote.new(note_id: node.target, content: node.content)] unless marker && marker[0] == 'footnote'

          inlines = convert_inlines(node.children)
          content = inlines.empty? ? node.content.to_s : inline_text(inlines)
          fields = with_field(marker[1], 'id', node.target)
          [Model::TypedNode.new(type_name: 'footnote', fields: fields, content: content,
                                inlines: inlines)]
        end

        def convert_footnote_reference(node)
          marker = typed_marker(node)
          return [Model::FootnoteReference.new(target: node.id)] unless marker && marker[0] == 'footnote'

          fields = with_field(marker[1], 'reuse', node.id)
          [Model::TypedNode.new(type_name: 'footnote', fields: fields, content: '', inlines: [])]
        end

        def convert_stem_element(node)
          marker = typed_marker(node)
          return [Model::Stem.new(content: node.content)] unless marker && marker[0] == 'math.formula'

          inlines = convert_inlines(node.children)
          content = inlines.empty? ? node.content.to_s : inline_text(inlines)
          [Model::TypedNode.new(type_name: 'math.formula', fields: marker[1],
                                content: content, inlines: inlines)]
        end

        def convert_typed_inline(node)
          inlines = convert_inlines(node.children)
          content = inlines.empty? ? node.content.to_s : inline_text(inlines)
          fields = Array(node.fields).map do |field|
            Model::NamedValue.new(name: field.key, value: field.value)
          end
          [Model::TypedNode.new(type_name: node.type_name, fields: fields,
                                content: content, inlines: inlines)]
        end

        # ---- inline ----

        def convert_inlines(nodes)
          Array(nodes).flat_map { |node| convert_inline(node) }
        end

        def convert_inline(node)
          case node
          when String then [Model::Text.new(text: node)]
          when CoreModel::TextContent then [Model::Text.new(text: node.text)]
          when CoreModel::BoldElement then [Model::Bold.new(children: convert_inlines(node.children))]
          when CoreModel::ItalicElement then [Model::Italic.new(children: convert_inlines(node.children))]
          when CoreModel::MonospaceElement
            [Model::Monospace.new(children: convert_inlines(node.children))]
          when CoreModel::SuperscriptElement
            [Model::Superscript.new(children: convert_inlines(node.children))]
          when CoreModel::SubscriptElement
            [Model::Subscript.new(children: convert_inlines(node.children))]
          when CoreModel::LinkElement
            [Model::Link.new(target: node.target, children: convert_inlines(node.children))]
          when CoreModel::CrossReferenceElement
            [Model::CrossReference.new(target: cross_reference_target(node), style: 'xref')]
          when CoreModel::StemElement then convert_stem_element(node)
          when CoreModel::FootnoteElement then convert_footnote_element(node)
          when CoreModel::FootnoteReference then convert_footnote_reference(node)
          when CoreModel::TypedInline then convert_typed_inline(node)
          when CoreModel::SpanElement
            span_inlines(node)
          when CoreModel::InlineElement
            [Model::Text.new(text: node.content.to_s)]
          else
            []
          end
        end

        def cross_reference_target(node)
          locality = Array(node.reference_args).first
          return node.target unless locality

          [node.target, locality.value].compact.join(',')
        end

        # A SpanElement is either a Selagraph interpolation or a role span;
        # the typed `interpolate` / `role` attribute ToCoreModel attached says
        # which, so nothing is inferred from the text.
        def span_inlines(node)
          name = Array(node.element_attributes).first&.name
          case name
          when 'interpolate'
            [Model::Interpolation.new(path: node.content)]
          when 'role'
            role = Array(node.element_attributes).first.value
            [Model::RoleSpan.new(role: role, text: node.content,
                                 inlines: convert_inlines(node.children))]
          else
            [Model::Text.new(text: node.content.to_s)]
          end
        end

        def inline_text(nodes)
          Array(nodes).map do |node|
            case node
            when Model::Text then node.text.to_s
            when Model::Entity then "&#{node.name};"
            when Model::Interpolation then "{ #{node.path} }"
            when Model::Insertion then "<#{node.target}>"
            when Model::CrossReference then "<<#{node.target}>>"
            when Model::Stem then "stem:[#{node.content}]"
            when Model::Footnote then "footnote:[#{node.content}]"
            when Model::FootnoteReference then "footnoteref:[#{node.target}]"
            when Model::Link then node.target.to_s
            when Model::RoleSpan then node.text.to_s
            when Model::TypedNode then Ceradoc::Selagraph::Serializer.new.serialize(node)
            when Model::Bold, Model::Italic, Model::Monospace,
                 Model::Superscript, Model::Subscript
              inline_text(node.children)
            else ''
            end
          end.join
        end

        def field_value(fields, name)
          fields.find { |field| field.name == name }&.value
        end
      end
    end
  end
end
