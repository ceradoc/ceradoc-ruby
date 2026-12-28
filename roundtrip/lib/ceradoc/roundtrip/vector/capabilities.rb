# frozen_string_literal: true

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
      # The two reach keys name the two layers of +LAYERS+:
      #
      #   parse   the format-model layer: the artifact carries a
      #           +model_bindings+ table, so the engine inflates the parse
      #           tree into the format's typed model nodes
      #           (ceradoc-rs#40 for RST, #675 for LaTeX and Selagraph)
      #   hub     the hub layer: the engine carries the format's
      #           CoreModel transform and serializer (ceradoc-rs#41 for
      #           LaTeX and Selagraph, ceradoc-rs#42 for RST, ceradoc-rs#58
      #           for CHAM; OSCAL's is serializer-only — CoreModel -> OSCAL
      #           catalog, with no parse lane)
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
            markdown: {
              parse: ->(text) { Ceradoc.parse(text, format: :markdown) },
              root: 'Ceradoc::CoreModel::DocumentElement'
            },
            latex: {
              parse: ->(text) { Ceradoc.parse(text, format: :latex) },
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
          asciidoc: { parse: true, hub: true },
          cham: { parse: true, hub: true },
          latex: { parse: true, hub: true },
          markdown: { parse: true, hub: true },
          oscal: { parse: false, hub: true },
          rst: { parse: true, hub: true },
          selagraph: { parse: true, hub: true }
        }.freeze

        # The reach key that names each layer of +LAYERS+.
        LAYER_REACH = { 'format-model' => :parse, 'hub' => :hub }.freeze

        # The order the reach statement lists the layers in: the parse
        # (format-model) lane first, then the hub lane it feeds.
        REACH_LAYERS = %w[format-model hub].freeze

        module_function

        def layer?(name) = LAYERS.key?(name)

        # @return [Boolean] whether the native engine reaches +layer+ for
        #   +format+, as this repository pins and proves it
        def native_lane?(layer, format)
          reach = NATIVE_REACH.fetch(format)
          reach.fetch(LAYER_REACH.fetch(layer))
        end

        # The formats whose every sealed layer has a native lane — the
        # derived one-release view of +NATIVE_REACH+ the manifest still
        # carries as +native_lane_formats+ for runners that predate the
        # per-layer statement.
        def native_lane_formats
          NATIVE_REACH.keys.select do |format|
            LAYERS.keys.all? { |layer| native_lane?(layer, format) }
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
          REACH_LAYERS.map do |layer|
            count = counts.fetch("#{layer}/#{format}", 0)
            if native_lane?(layer, format)
              "#{format}/#{layer}: covered (native lane; #{count} vectors)"
            else
              "#{format}/#{layer}: not covered (no native lane; #{count} vectors)"
            end
          end
        end

        # @return [Array<String>] layers whose parse lane supports +format+
        def layers_for(format)
          LAYERS.filter_map { |layer, formats| layer if formats.key?(format) }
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
