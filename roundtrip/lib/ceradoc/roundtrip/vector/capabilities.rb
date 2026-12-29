# frozen_string_literal: true

require 'stringio'

module Ceradoc
  module Roundtrip
    class Vector
      # What the generated machinery can do for each layer today, and
      # the Ruby runtime's lane through it.
      #
      # Sealing uses ONLY lutaml-generated serialization
      # (to_json/to_yaml) and loading (from_json/from_yaml) — no
      # hand-rolled data shaping. Two lanes are currently unavailable
      # for both layers and are omitted from every vector:
      #
      # - xml: both layers' root models are type-only (no element
      #   declared), so lutaml raises TypeOnlyMappingError; the
      #   CoreModel XML lane is being fixed separately (#405).
      # - toml: requires a tomlib/toml-rb adapter that the bundle
      #   does not carry.
      #
      # == Native reach, per (format, layer)
      #
      # +NATIVE_REACH+ records which layers the native engine (ceradoc-rs)
      # reaches for each format, as THIS repository pins and proves it: a
      # layer is +true+ only when the pinned engine carries the lane and
      # the Ruby shadow lane (native_shadow_spec.rb) compares it against
      # the sealed vectors. Only a +true+ layer gets the cross-runtime leg
      # of parity; every other vector seals the Ruby lane against itself
      # (byte equality, generated-loader structural equality, the producer
      # ratchet) — a regression net, NOT a cross-runtime parity claim.
      #
      # The reach keys name the layers of +LAYERS+:
      #
      #   parse   the format-model layer: the artifact carries a
      #           +model_bindings+ table, so the engine inflates the parse
      #           tree into the format's typed model nodes
      #           (ceradoc-rs#40 for RST, #675 for LaTeX and Selagraph)
      #   hub     the hub layer: the engine carries the format's
      #           CoreModel transform and serializer (ceradoc-rs#41 for
      #           LaTeX and Selagraph, ceradoc-rs#42 for RST, ceradoc-rs#58
      #           for CHAM; HTML's lane is moxml/leptris rather than a PARG
      #           artifact, so HTML has a hub lane and no format-model lane;
      #           OSCAL's is serializer-only — CoreModel -> OSCAL catalog,
      #           with no parse lane). The container formats sit here only
      #           (ceradoc-rs#57): ODT is input-only, so its hub lane is
      #           parse-to-CoreModel (the Ruby lane has no writer either);
      #           DOCX's hub lane is parse + package serializer. Neither has
      #           a +.parg+ format-model grammar, so both state +parse:
      #           false+ and seal hub vectors only.
      #   mirror  the serializer-only lane: the engine projects the
      #           CoreModel hub to the ProseMirror-compatible Mirror node
      #           tree (ceradoc-rs#31). There is no Mirror parse lane, so
      #           the key is stated only for the formats that seal Mirror
      #           vectors.
      #
      # A +false+ would be a statement about the pin, not about the
      # engine's source tree: a lane the engine carries elsewhere but
      # this repository's pin predates is reported as not covered by
      # every conformance runner until the pin and the shadow lane land
      # (that was RST's hub lane between ceradoc-rs#42 and #695).
      module Capabilities
        LAYERS = {
          'hub' => {
            asciidoc: {
              parse: ->(text) { Ceradoc.parse(text, format: :asciidoc) },
              root: 'Ceradoc::CoreModel::DocumentElement'
            },
            docx: {
              parse: ->(bytes) { Ceradoc::Docx.parse_to_core(StringIO.new(bytes.b)) },
              root: 'Ceradoc::CoreModel::DocumentElement'
            },
            latex: {
              parse: ->(text) { Ceradoc.parse(text, format: :latex) },
              root: 'Ceradoc::CoreModel::DocumentElement'
            },
            markdown: {
              parse: ->(text) { Ceradoc.parse(text, format: :markdown) },
              root: 'Ceradoc::CoreModel::DocumentElement'
            },
            odt: {
              parse: ->(bytes) { Ceradoc.parse(bytes, format: :odt) },
              root: 'Ceradoc::CoreModel::DocumentElement'
            },
            rst: {
              parse: ->(text) { Ceradoc.parse(text, format: :rst) },
              root: 'Ceradoc::CoreModel::DocumentElement'
            },
            selagraph: {
              parse: ->(text) { Ceradoc.parse(text, format: :selagraph) },
              root: 'Ceradoc::CoreModel::DocumentElement'
            },
            html: {
              parse: ->(text) { Ceradoc.parse(text, format: :html) },
              root: 'Ceradoc::CoreModel::DocumentElement'
            },
            cham: {
              parse: ->(text) { Ceradoc.parse(text, format: :cham) },
              root: 'Ceradoc::CoreModel::DocumentElement'
            }
          },
          'format-model' => {
            asciidoc: {
              parse: ->(text) { Ceradoc::AsciiDoc.parse(text) },
              root: 'Ceradoc::AsciiDoc::Model::Document'
            },
            markdown: {
              parse: ->(text) { Ceradoc::Markdown.parse(text) },
              root: 'Ceradoc::Markdown::Document'
            },
            latex: {
              parse: ->(text) { Ceradoc::Latex.parse(text) },
              root: 'Ceradoc::Latex::Model::Document'
            },
            rst: {
              parse: ->(text) { Ceradoc::Rst.parse(text) },
              root: 'Ceradoc::Rst::Model::Document'
            },
            selagraph: {
              parse: ->(text) { Ceradoc::Selagraph.parse(text) },
              root: 'Ceradoc::Selagraph::Model::Document'
            },
            cham: {
              parse: ->(text) { Ceradoc::Cham.parse(text) },
              root: 'Ceradoc::Cham::Model::Document'
            }
          },
          # Serializer-side lane: the source format parses to the CoreModel
          # hub, which `Ceradoc::Mirror.transform` projects to the
          # ProseMirror-compatible Mirror node tree (ceradoc-rs#31). Only the
          # listed cases seal a Mirror vector (a representative set of
          # CoreModel shapes); `cases` restricts the layer to them.
          'mirror' => {
            asciidoc: {
              parse: ->(text) { Ceradoc::Mirror.transform(Ceradoc.parse(text, format: :asciidoc)) },
              root: 'Ceradoc::Mirror::Node::Document',
              cases: %w[
                asciidoc:edge/paragraph-no-trailing-newline
                asciidoc:edge/nested-sections
                asciidoc:edge/nested-unordered
                asciidoc:edge/nested-ordered
                asciidoc:edge/definition-list
                asciidoc:edge/listing-block
                asciidoc:edge/admonition
                asciidoc:edge/table
                asciidoc:edge/inline-markup
                asciidoc:edge/link-and-xref
                asciidoc:edge/title-only
                asciidoc:edge/unicode
              ].freeze
            },
            markdown: {
              parse: ->(text) { Ceradoc::Mirror.transform(Ceradoc.parse(text, format: :markdown)) },
              root: 'Ceradoc::Mirror::Node::Document',
              cases: %w[
                markdown:edge/paragraph-no-trailing-newline
                markdown:edge/atx-levels
                markdown:edge/emphasis-markers
                markdown:edge/fenced-code
                markdown:edge/blockquote
                markdown:edge/table
                markdown:edge/nested-unordered
                markdown:edge/link-and-image
                markdown:edge/horizontal-rule
                markdown:edge/hard-break
                markdown:edge/setext
                markdown:edge/ordered-start
                markdown:edge/unicode
              ].freeze
            },
            html: {
              parse: ->(text) { Ceradoc::Mirror.transform(Ceradoc.parse(text, format: :html)) },
              root: 'Ceradoc::Mirror::Node::Document',
              cases: %w[
                html:roundtrip/corpus/html/blockquote.html
                html:roundtrip/corpus/html/code.html
                html:roundtrip/corpus/html/headings-paragraphs.html
                html:roundtrip/corpus/html/lists.html
                html:roundtrip/corpus/html/table.html
              ].freeze
            }
          }
        }.freeze

        SEALED_FORMATS = %i[json yaml].freeze

        # The reach of the native engine per (format, layer), in the order
        # the manifest states it (sorted by format). See the module
        # comment for what a +false+ means.
        # The serializer-only formats: no parse lane, only a CoreModel ->
        # output serializer in the engine. OSCAL's lane is recorded as
        # parse=false, hub=true and carries no corpus vectors — the shared
        # OSCAL fixture in native_shadow_spec.rb proves it.
        SERIALIZER_ONLY_FORMATS = %i[oscal].freeze

        NATIVE_REACH = {
          asciidoc: { parse: true, hub: true, mirror: true },
          cham: { parse: true, hub: true },
          docx: { parse: false, hub: true },
          html: { parse: false, hub: true, mirror: true },
          latex: { parse: true, hub: true },
          markdown: { parse: true, hub: true, mirror: true },
          odt: { parse: false, hub: true },
          oscal: { parse: false, hub: true },
          rst: { parse: true, hub: true },
          selagraph: { parse: true, hub: true }
        }.freeze

        # The reach key that names each layer of +LAYERS+.
        LAYER_REACH = { 'format-model' => :parse, 'hub' => :hub, 'mirror' => :mirror }.freeze

        # The order the reach statement lists the layers in: the parse
        # (format-model) lane first, then the hub lane it feeds, then the
        # serializer-only Mirror projection.
        REACH_LAYERS = %w[format-model hub mirror].freeze

        module_function

        def layer?(name) = LAYERS.key?(name)

        # @return [Boolean] whether the native engine reaches +layer+ for
        #   +format+, as this repository pins and proves it
        def native_lane?(layer, format)
          reach = NATIVE_REACH.fetch(format)
          reach.fetch(LAYER_REACH.fetch(layer), false)
        end

        # The formats whose every sealed layer has a native lane — the
        # derived one-release view of +NATIVE_REACH+ the manifest still
        # carries as +native_lane_formats+ for runners that predate the
        # per-layer statement. A format with no Mirror reach key has no
        # Mirror layer to block it (matching the Rust `full()`).
        def native_lane_formats
          NATIVE_REACH.keys.select do |format|
            reach = NATIVE_REACH.fetch(format)
            reach[:parse] && reach[:hub] && reach.fetch(:mirror, true)
          end.sort
        end

        # @return [Array<String>] the reach statement, one line per
        #   (format, layer) that seals vectors — the same lines the Rust,
        #   Python and TypeScript conformance runners print from the
        #   manifest (+counts+ maps "<layer>/<format>" to its vectors)
        def coverage_lines(counts)
          NATIVE_REACH.keys.map { |format| coverage_format_lines(format, counts) }.flatten
        end

        def coverage_format_lines(format, counts)
          REACH_LAYERS.filter_map do |layer|
            count = counts.fetch("#{layer}/#{format}", 0)
            # A Mirror lane line is stated only for a format that seals a
            # Mirror vector (the manifest's reach states the key only for
            # those formats).
            next if layer == 'mirror' && (count.zero? || !NATIVE_REACH.fetch(format).key?(:mirror))

            if native_lane?(layer, format)
              "#{format}/#{layer}: covered (native lane; #{count} vectors)"
            else
              "#{format}/#{layer}: not covered (no native lane; #{count} vectors)"
            end
          end
        end

        # @return [Array<String>] layers whose parse lane supports +format+;
        #   a layer restricted to a +cases+ list applies only to those case
        #   ids
        def layers_for(format, case_id = nil)
          LAYERS.filter_map do |layer, formats|
            spec = formats[format]
            next unless spec
            next if spec[:cases] && !(case_id && spec[:cases].include?(case_id))

            layer
          end
        end

        def formats(layer) = LAYERS.fetch(layer).keys

        def root(layer, format)
          Object.const_get(LAYERS.fetch(layer).fetch(format).fetch(:root))
        end

        # The Ruby runtime's lane for one (layer, format): parse the
        # input with the layer's parser, serialize and load with the
        # lutaml-generated methods. Other runtimes (#390) supply their
        # own lane with the same shape.
        def ruby_lane(layer, format)
          spec = LAYERS.fetch(layer).fetch(format)
          root = root(layer, format)
          VectorHarness::Lane.new(
            name: "ruby/#{layer}/#{format}",
            parse: spec.fetch(:parse),
            serializers: SEALED_FORMATS.to_h { |fmt| [fmt, ->(model) { model.public_send("to_#{fmt}") }] },
            loaders: SEALED_FORMATS.to_h { |fmt| [fmt, ->(bytes) { root.public_send("from_#{fmt}", bytes) }] }
          )
        end
      end
    end
  end
end
