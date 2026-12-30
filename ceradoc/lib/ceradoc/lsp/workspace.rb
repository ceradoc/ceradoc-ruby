# frozen_string_literal: true

module Ceradoc
  module Lsp
    # Workspace-wide navigation for the language server (#764): anchor
    # definitions, cross-references and local links over the open
    # documents and the files they include.
    #
    # The workspace is the set of documents the server holds, plus every
    # file those documents `include::`. An anchor is either an explicit
    # one written in the source (`[[id]]`, `[#id]`, `anchor:id[]`, a
    # Markdown `{#id}`) or an id the format gives a node in the CoreModel
    # (an AsciiDoc section heading). A reference is an AsciiDoc
    # `<<target>>` / `xref:target[]` or a Markdown link; the target is
    # parsed through {Ceradoc::Reference::Address}, the same address
    # vocabulary the reference resolver uses.
    #
    # Resolution lives here, not in the server: {Server} only shapes the
    # {Anchor}/{Reference}/{Link}/{Target} answers onto the protocol.
    class Workspace
      # One anchor definition: the name, the defining document, its
      # zero-based line and the range of the anchor token (the id itself,
      # or the heading line for an auto-generated section id).
      Anchor = Struct.new(:name, :uri, :line, :range, :explicit,
                          keyword_init: true)

      # One cross-reference: the whole token's range, the range of the
      # anchor name inside it (what rename replaces), the document part
      # when the target is `path#anchor`, and the anchor name.
      Reference = Struct.new(:uri, :line, :range, :target_range,
                             :document_target, :anchor_name, :anchor_range,
                             :kind, keyword_init: true)

      # One local link target: an `include::`, `image::` or local
      # `link:` directive (a Markdown image or path link too).
      Link = Struct.new(:uri, :line, :range, :target, :target_uri, :kind,
                        keyword_init: true)

      # A resolved destination: the document uri, line and range, plus
      # the anchor name when the destination is an anchor.
      Target = Struct.new(:uri, :line, :range, :anchor_name,
                          keyword_init: true)

      # The answer to `textDocument/prepareRename`: the range the new
      # name replaces and the current name as the placeholder.
      Prepare = Struct.new(:range, :placeholder, keyword_init: true)

      # One replacement inside a document: a range and its new text.
      Edit = Struct.new(:range, :new_text, keyword_init: true)

      ADOC_ANGLE_XREF = /<<([^<>\n]+?)>>/
      ADOC_MACRO_XREF = /(?<![\w])xref:([^\s\[]+)\[[^\]]*\]/
      ADOC_BLOCK_ANCHOR = /(?<!\[)\[\[([^\s\[\],]+)(?:,[^\]]*)?\]\](?!\])/
      ADOC_ATTR_ANCHOR = /\A[ \t]*\[#([^\s\].,%]+)/
      ADOC_INLINE_ANCHOR = /(?<![\w])anchor:([^\s\[]+)\[/
      ADOC_INCLUDE = /\A[ \t]*include::([^\s\[]+)\[[^\]]*\]/
      ADOC_IMAGE = /(?<![\w])image::?([^\s\[]+)\[[^\]]*\]/
      ADOC_LINK = /(?<![\w])link:([^\s\[]+)\[[^\]]*\]/
      MD_LINK = /(!?)\[([^\]]*)\]\(([^)\s]+)(?:\s+"[^"]*")?\)/
      MD_HEADING = /\A(\#{1,6})[ \t]+(.*?)[ \t]*#*[ \t]*\z/
      MD_HEADING_ID = /\A(.*?)[ \t]*\{#([^}\s]+)\}[ \t]*\z/
      URL_SCHEME = /\A[a-z][a-z0-9+.-]*:/i

      # @param documents [Array<Ceradoc::Lsp::Document>] the open documents
      def initialize(documents)
        @documents = {}
        @order = []
        @anchors = {}
        @references = {}
        @links = {}
        documents.each { |document| index_document(document) }
        @order.dup.each { |uri| expand_includes(uri, []) }
      end

      # ---- queries the server answers from ----

      # The destination of the xref, anchor or local link under
      # +position+.
      #
      # @param uri [String] the document uri
      # @param position [Ceradoc::Lint::Channel::Lsp::Position]
      # @return [Target, nil]
      def definition(uri, position)
        anchor = anchor_at(uri, position)
        return target_from_anchor(anchor) if anchor

        reference = reference_at(uri, position)
        return resolve_reference(reference) if reference

        link = link_at(uri, position)
        return link_target(link) if link

        nil
      end

      # The document links of one document: its includes, images and
      # local path links, each with the resolved target uri.
      #
      # @param uri [String] the document uri
      # @return [Array<Link>]
      def document_links(uri)
        Array(@links[uri]).reject { |link| link.target_uri.nil? }
      end

      # Every xref pointing at the anchor under +position+, across the
      # workspace.
      #
      # @param uri [String] the document uri
      # @param position [Ceradoc::Lint::Channel::Lsp::Position]
      # @param include_declaration [Boolean] also report the anchor
      #   definition itself
      # @return [Array<Target>]
      def references_at(uri, position, include_declaration: false)
        identity = anchor_identity_at(uri, position)
        return [] if identity.nil?

        targets = []
        @order.each do |doc_uri|
          Array(@references[doc_uri]).each do |reference|
            next if reference.anchor_name.nil?
            next unless same_anchor?(resolve_reference(reference), identity)

            targets << Target.new(uri: reference.uri, line: reference.line,
                                  range: reference.range,
                                  anchor_name: reference.anchor_name)
          end
        end
        if include_declaration
          anchor_definitions(identity[:uri], identity[:name]).each do |anchor|
            targets << target_from_anchor(anchor)
          end
        end
        targets
      end

      # The range and placeholder `textDocument/prepareRename` answers
      # with, or nil when the position names no renameable anchor.
      #
      # @param uri [String] the document uri
      # @param position [Ceradoc::Lint::Channel::Lsp::Position]
      # @return [Prepare, nil]
      def prepare_rename(uri, position)
        anchor = anchor_at(uri, position)
        return Prepare.new(range: anchor.range, placeholder: anchor.name) if anchor

        reference = reference_at(uri, position)
        return nil if reference.nil? || reference.anchor_name.nil?

        identity = anchor_identity_at(uri, position)
        return nil if identity.nil?

        range = reference.anchor_range || reference.target_range
        Prepare.new(range: range, placeholder: identity[:name])
      end

      # Rename the anchor under +position+ and update every xref to it
      # across the workspace.
      #
      # @param uri [String] the document uri
      # @param position [Ceradoc::Lint::Channel::Lsp::Position]
      # @param new_name [String] the new anchor name
      # @return [Hash{String => Array<Edit>}, nil] edits by document uri,
      #   nil when the position names no renameable anchor
      def rename(uri, position, new_name)
        return nil if new_name.nil? || new_name.empty?

        identity = anchor_identity_at(uri, position)
        return nil if identity.nil?

        edits = {}
        anchor_definitions(identity[:uri], identity[:name]).each do |anchor|
          next unless anchor.explicit

          add_edit(edits, anchor.uri, anchor.range, new_name)
        end
        @order.each do |doc_uri|
          Array(@references[doc_uri]).each do |reference|
            next if reference.anchor_name.nil? || reference.anchor_range.nil?
            next unless same_anchor?(resolve_reference(reference), identity)

            add_edit(edits, reference.uri, reference.anchor_range, new_name)
          end
        end
        edits.transform_values { |list| dedupe_edits(list) }
      end

      private

      # ---- indexing ----

      def index_document(document)
        return if @documents.key?(document.uri)

        @documents[document.uri] = document
        @order << document.uri
        format = Languages.format_for(document)
        @anchors[document.uri] = anchors_for(document, format)
        @references[document.uri] = references_for(document, format)
        @links[document.uri] = links_for(document, format)
      end

      # Load the files the document includes, and their includes,
      # index them as workspace documents, cycle-safe.
      def expand_includes(uri, chain)
        return if chain.include?(uri)

        Array(@links[uri]).each do |link|
          next unless link.kind == :include
          next if link.target_uri.nil? || @documents.key?(link.target_uri)

          path = Languages.path_of(link.target_uri)
          next if path.nil? || !File.file?(path)

          text = File.read(path)
          index_document(Document.new(uri: link.target_uri, language_id: nil,
                                      version: nil, text: text))
          expand_includes(link.target_uri, chain + [uri])
        rescue SystemCallError
          next
        end
      end

      def anchors_for(document, format)
        explicit = explicit_anchors(document, format)
        names = explicit.map(&:name)
        generated = core_anchors(document, format).reject do |anchor|
          names.include?(anchor.name)
        end
        explicit + generated
      end

      # ---- anchor scanning ----

      def explicit_anchors(document, format)
        anchors = []
        each_line(document.text) do |line, number|
          case format
          when :asciidoc
            scan_adoc_anchors(anchors, document.uri, line, number)
          when :markdown
            scan_md_anchors(anchors, document.uri, line, number)
          end
        end
        anchors
      end

      def scan_adoc_anchors(anchors, uri, line, number)
        line.scan(ADOC_BLOCK_ANCHOR) do
          match = Regexp.last_match
          anchors << Anchor.new(
            name: match[1], uri: uri, line: number,
            range: range_for(line, number, match.begin(1), match.end(1)),
            explicit: true
          )
        end
        attribute = ADOC_ATTR_ANCHOR.match(line)
        if attribute
          anchors << Anchor.new(
            name: attribute[1], uri: uri, line: number,
            range: range_for(line, number, attribute.begin(1),
                             attribute.end(1)),
            explicit: true
          )
        end
        line.scan(ADOC_INLINE_ANCHOR) do
          match = Regexp.last_match
          anchors << Anchor.new(
            name: match[1], uri: uri, line: number,
            range: range_for(line, number, match.begin(1), match.end(1)),
            explicit: true
          )
        end
      end

      def scan_md_anchors(anchors, uri, line, number)
        heading = MD_HEADING.match(line)
        return unless heading

        content = heading[2]
        explicit = MD_HEADING_ID.match(content)
        if explicit
          anchors << Anchor.new(
            name: explicit[2], uri: uri, line: number,
            range: range_for(line, number,
                             heading.begin(2) + explicit.begin(2),
                             heading.begin(2) + explicit.end(2)),
            explicit: true
          )
          return
        end

        name = markdown_slug(content)
        return if name.empty?

        anchors << Anchor.new(
          name: name, uri: uri, line: number,
          range: Text.line_range(@documents[uri].text, number),
          explicit: false
        )
      end

      def markdown_slug(text)
        text.downcase.gsub(/[^\p{Alnum}\s_-]/, '').strip.gsub(/\s+/, '-')
      end

      # Anchors the CoreModel itself gives nodes: AsciiDoc section
      # headings carry generated ids whose source line is recorded on
      # the SectionElement.
      def core_anchors(document, format)
        return [] if format.nil?

        core = Ceradoc.parse(document.text, format: format)
        anchors = []
        Ceradoc::Lint::Walker.nodes(core).each do |node|
          next unless node.is_a?(Ceradoc::CoreModel::Base)

          name = node.id
          next if name.nil? || name.empty?

          line = anchor_line_of(node)
          next if line.nil?

          anchors << Anchor.new(name: name, uri: document.uri, line: line,
                                range: core_anchor_range(document, line),
                                explicit: false)
        end
        anchors
      rescue StandardError
        []
      end

      def anchor_line_of(node)
        line = node.source_line
        return line - 1 if line&.positive?
        return 0 if node.is_a?(Ceradoc::CoreModel::HeaderElement)

        nil
      end

      def core_anchor_range(document, line)
        if line < Text.line_count(document.text)
          Text.line_range(document.text, line)
        else
          Text.range(Text.position(line, 0), Text.position(line, 0))
        end
      end

      # ---- reference and link scanning ----

      def references_for(document, format)
        references = []
        each_line(document.text) do |line, number|
          case format
          when :asciidoc
            scan_adoc_references(references, document.uri, line, number)
          when :markdown
            scan_md_references(references, document.uri, line, number)
          end
        end
        references
      end

      def scan_adoc_references(references, uri, line, number)
        line.scan(ADOC_ANGLE_XREF) do
          match = Regexp.last_match
          add_angle_xref(references, uri, line, number, match)
        end
        line.scan(ADOC_MACRO_XREF) do
          match = Regexp.last_match
          add_xref(references, uri, line, number,
                   match.begin(0), match.end(0), match[1], match.begin(1))
        end
      end

      def add_angle_xref(references, uri, line, number, match)
        inner = match[1]
        comma = inner.index(',')
        raw_target = comma ? inner[0...comma] : inner
        add_xref(references, uri, line, number,
                 match.begin(0), match.end(0), raw_target, match.begin(1))
      end

      def add_xref(references, uri, line, number,
                   token_begin, token_end, raw_target, raw_target_begin)
        stripped = raw_target.strip
        return if stripped.empty?

        document_target, anchor_name, anchor_offset =
          parse_xref_target(stripped)
        return if document_target.nil? && anchor_name.nil?

        target_begin = raw_target_begin + (raw_target.index(stripped) || 0)
        anchor_range = if anchor_name
                         range_for(line, number,
                                   target_begin + anchor_offset,
                                   target_begin + anchor_offset +
                                     anchor_name.length)
                       end
        references << Reference.new(
          uri: uri, line: number,
          range: range_for(line, number, token_begin, token_end),
          target_range: range_for(line, number, target_begin,
                                  target_begin + stripped.length),
          document_target: document_target,
          anchor_name: anchor_name,
          anchor_range: anchor_range,
          kind: :xref
        )
      end

      # The target address parsed through the library's address scheme
      # table: an anchor name, or a document path plus optional anchor.
      # Returns [document_target, anchor_name, anchor_offset].
      def parse_xref_target(raw)
        address = Ceradoc::Reference::Address.parse(
          raw, hint: Ceradoc::Reference::Address.xref_hint(raw)
        )
        case address.scheme
        when 'anchor'
          name = address.target.to_s
          return [nil, nil, 0] if name.empty?

          offset = raw.index(name) || (raw.start_with?('#') ? 1 : 0)
          [nil, name, offset]
        when 'path'
          anchor = address.fragment
          anchor = nil if anchor.nil? || anchor.empty?
          offset = anchor ? (raw.index('#') || 0) + 1 : 0
          [address.target.to_s, anchor, offset]
        end
      rescue Ceradoc::Reference::Address::ParseError
        nil
      end

      def scan_md_references(references, uri, line, number)
        line.scan(MD_LINK) do
          match = Regexp.last_match
          next if match[1] == '!'

          add_md_reference(references, uri, line, number, match)
        end
      end

      def add_md_reference(references, uri, line, number, match)
        target = match[3]
        return if target.start_with?('<') || external_target?(target)
        return if target.start_with?('#') && target.length == 1

        if target.start_with?('#')
          anchor = target[1..]
          references << Reference.new(
            uri: uri, line: number,
            range: range_for(line, number, match.begin(0), match.end(0)),
            target_range: range_for(line, number, match.begin(3),
                                    match.end(3)),
            document_target: nil,
            anchor_name: anchor,
            anchor_range: range_for(line, number, match.begin(3) + 1,
                                    match.end(3)),
            kind: :xref
          )
          return
        end

        hash = target.index('#')
        return if hash.nil?

        anchor = target[(hash + 1)..]
        return if anchor.nil? || anchor.empty?

        references << Reference.new(
          uri: uri, line: number,
          range: range_for(line, number, match.begin(0), match.end(0)),
          target_range: range_for(line, number, match.begin(3),
                                  match.end(3)),
          document_target: target[0...hash],
          anchor_name: anchor,
          anchor_range: range_for(line, number,
                                  match.begin(3) + hash + 1,
                                  match.end(3)),
          kind: :xref
        )
      end

      def links_for(document, format)
        links = []
        each_line(document.text) do |line, number|
          case format
          when :asciidoc
            scan_adoc_links(links, document.uri, line, number)
          when :markdown
            scan_md_links(links, document.uri, line, number)
          end
        end
        links
      end

      def scan_adoc_links(links, uri, line, number)
        include_match = ADOC_INCLUDE.match(line)
        add_link(links, uri, line, number, include_match, 1, :include) if include_match
        line.scan(ADOC_IMAGE) do
          match = Regexp.last_match
          add_link(links, uri, line, number, match, 1, :image)
        end
        line.scan(ADOC_LINK) do
          match = Regexp.last_match
          next if match[1].start_with?('#')

          add_link(links, uri, line, number, match, 1, :link)
        end
      end

      def scan_md_links(links, uri, line, number)
        line.scan(MD_LINK) do
          match = Regexp.last_match
          target = match[3]
          next if target.start_with?('#') || external_target?(target)
          next if target.start_with?('<')

          add_link(links, uri, line, number, match, 3,
                   match[1] == '!' ? :image : :link)
        end
      end

      def add_link(links, uri, line, number, match, group, kind)
        raw = match[group]
        return if raw.nil? || raw.empty? || external_target?(raw)

        target_uri = link_target_uri(raw, uri, include_fragment: kind != :include)
        return if target_uri.nil?

        links << Link.new(
          uri: uri, line: number,
          range: range_for(line, number, match.begin(0), match.end(0)),
          target: raw, target_uri: target_uri, kind: kind
        )
      end

      def link_target_uri(raw, from_uri, include_fragment: true)
        path_part, fragment = raw.split('#', 2)
        return nil if path_part.nil? || path_part.empty?
        return nil if external_target?(path_part)

        absolute = if path_part.start_with?('/')
                     path_part
                   elsif (dir = Languages.dir_of(from_uri))
                     File.expand_path(path_part, dir)
                   else
                     File.expand_path(path_part)
                   end
        uri = Languages.uri_of(absolute)
        if include_fragment && fragment && !fragment.empty?
          "#{uri}##{fragment}"
        else
          uri
        end
      end

      def external_target?(target)
        target.match?(URL_SCHEME)
      end

      # ---- resolution ----

      def anchor_definitions(uri, name)
        Array(@anchors[uri]).select { |anchor| anchor.name == name }
      end

      def anchor_in(uri, name)
        anchor_definitions(uri, name).first
      end

      def resolve_anchor(name, from_uri)
        anchor = anchor_in(from_uri, name)
        return target_from_anchor(anchor) if anchor

        include_uris_of(from_uri).each do |uri|
          anchor = anchor_in(uri, name)
          return target_from_anchor(anchor) if anchor
        end

        others = @order.reject do |uri|
          uri == from_uri || include_uris_of(from_uri).include?(uri)
        end
        others.each do |uri|
          anchor = anchor_in(uri, name)
          return target_from_anchor(anchor) if anchor
        end
        nil
      end

      def resolve_anchor_in_document(uri, name)
        anchor = anchor_in(uri, name)
        return target_from_anchor(anchor) if anchor

        include_uris_of(uri).each do |included|
          anchor = anchor_in(included, name)
          return target_from_anchor(anchor) if anchor
        end
        nil
      end

      def resolve_reference(reference)
        if reference.document_target
          uri = document_uri_for(reference.document_target, reference.uri)
          return nil if uri.nil?

          return document_start_target(uri) if reference.anchor_name.nil? || reference.anchor_name.empty?

          resolve_anchor_in_document(uri, reference.anchor_name)
        elsif reference.anchor_name
          resolve_anchor(reference.anchor_name, reference.uri)
        end
      end

      def document_uri_for(path, from_uri)
        return nil if path.nil? || path.empty? || external_target?(path)

        candidates = []
        if (dir = Languages.dir_of(from_uri))
          candidates << File.expand_path(path, dir)
        end
        candidates << File.expand_path(path)

        candidates.each do |candidate|
          uri = documents_by_path[candidate]
          return uri if uri
        end
        return nil if path.include?('/')

        matches = documents_by_path.select do |absolute, _uri|
          File.basename(absolute) == path
        end
        matches.length == 1 ? matches.values.first : nil
      end

      def documents_by_path
        @documents_by_path ||= @documents.each_key.with_object({}) do |uri, map|
          path = Languages.path_of(uri)
          map[File.expand_path(path)] = uri if path
        end
      end

      def include_uris_of(uri)
        result = []
        visited = [uri]
        queue = include_targets(uri)
        until queue.empty?
          current = queue.shift
          next if visited.include?(current)

          visited << current
          result << current
          queue.concat(include_targets(current))
        end
        result
      end

      def include_targets(uri)
        Array(@links[uri]).select { |link| link.kind == :include }
                          .filter_map do |link|
          target = link.target_uri.to_s.split('#', 2).first
          target if @documents.key?(target)
        end
      end

      def target_from_anchor(anchor)
        Target.new(uri: anchor.uri, line: anchor.line, range: anchor.range,
                   anchor_name: anchor.name)
      end

      def document_start_target(uri)
        document = @documents[uri]
        range = if document && Text.line_count(document.text).positive?
                  Text.line_range(document.text, 0)
                else
                  Text.range(Text.position(0, 0), Text.position(0, 0))
                end
        Target.new(uri: uri, line: 0, range: range, anchor_name: nil)
      end

      def link_target(link)
        return nil if link.target_uri.nil?

        base = link.target_uri.split('#', 2).first
        path = Languages.path_of(base)
        return nil if path.nil?

        uri = documents_by_path[File.expand_path(path)]
        return nil if uri.nil?

        document_start_target(uri)
      end

      # ---- cursor lookups ----

      def anchor_at(uri, position)
        Array(@anchors[uri]).find { |anchor| covers?(anchor.range, position) }
      end

      def reference_at(uri, position)
        Array(@references[uri]).find do |reference|
          covers?(reference.range, position)
        end
      end

      def link_at(uri, position)
        Array(@links[uri]).find { |link| covers?(link.range, position) }
      end

      def covers?(range, position)
        line = position.line
        return false unless range.start.line == line && range.end.line == line

        position.character.between?(range.start.character, range.end.character)
      end

      # The anchor a rename/references request at +position+ is about:
      # the anchor definition under the cursor, or the anchor a
      # reference under the cursor resolves to.
      def anchor_identity_at(uri, position)
        anchor = anchor_at(uri, position)
        return { uri: anchor.uri, name: anchor.name } if anchor

        reference = reference_at(uri, position)
        return nil if reference.nil? || reference.anchor_name.nil?

        target = resolve_reference(reference)
        return nil if target.nil? || target.anchor_name.nil?

        { uri: target.uri, name: target.anchor_name }
      end

      def same_anchor?(target, identity)
        return false if target.nil?

        target.uri == identity[:uri] && target.anchor_name == identity[:name]
      end

      def add_edit(edits, uri, range, new_name)
        list = (edits[uri] ||= [])
        list << Edit.new(range: range, new_text: new_name)
      end

      def dedupe_edits(edits)
        seen = {}
        unique = edits.each_with_object([]) do |edit, list|
          key = [edit.range.start.line, edit.range.start.character,
                 edit.range.end.line, edit.range.end.character,
                 edit.new_text]
          next if seen[key]

          seen[key] = true
          list << edit
        end
        unique.sort_by do |edit|
          [edit.range.start.line, edit.range.start.character]
        end
      end

      # ---- text helpers ----

      def each_line(text)
        text.lines.each_with_index do |raw, index|
          yield raw.chomp, index
        end
      end

      def range_for(line, line_number, start_char, end_char)
        Text.range(
          Text.position(line_number, utf16_offset(line, start_char)),
          Text.position(line_number, utf16_offset(line, end_char))
        )
      end

      def utf16_offset(line, char_index)
        line[0, char_index].to_s.encode(Encoding::UTF_16LE).bytesize / 2
      end
    end
  end
end
