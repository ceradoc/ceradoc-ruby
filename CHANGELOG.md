## [Unreleased]

### Added

- Include trusted roots and provenance (#836): `Ceradoc.resolve_includes`
  accepts `trusted_roots:` (paths may traverse into those roots but are
  rejected outside them with diagnostic `INC005` before raising
  `UnsafeIncludeError`) and `provenance:` (a caller-owned array filled with
  `Ceradoc::IncludeProvenance::Edge` records carrying source file, target,
  resolved path, line, depth and format).
- External-asset manifest (#837): `Ceradoc.manifest(sources)` runs the
  external-reference check and validation lifecycle over a document set and
  its include closure, adding SHA-256 checksums and sizes for
  readable local assets without retaining content; missing and invalid
  assets are reported before compile.
- Hook failure diagnostics and per-document plugin context (#838):
  `Hooks::Registry` records structured `HOOK001` `Ceradoc::Lint::Diagnostic`
  findings naming the failing hook, hook point, error class and callback
  source file/line (in both skip and strict modes), and exposes
  `with_document`/`document` (`Ceradoc::Hooks.with_document`,
  `Ceradoc::Hooks.current_document`) for per-document plugin state.
- Structured inline tokens (#839): `CoreModel::InlineToken` and
  `InlineContent.tokens_of` / `#inline_tokens` expose a flat token stream
  (text, emphasis open/close pairs with nesting depth, hard and soft line
  breaks, links, xrefs, stems, footnotes and table-cell content) with
  `source_line` preserved instead of pre-merged strings.
- Content-addressed `Ceradoc::ParseCache` (#840): caches CoreModel parses by
  format, content hash and options, records hits/misses and accumulated
  `parse_seconds`, exposes `stats`, and plugs into `resolve_includes`'s
  `parse_cache:` contract (Hash-compatible).
- Single-pass AsciiDoc parse pair: `Ceradoc::AsciiDoc.parse_with_core`
  returns the AsciiDoc format model and rich CoreModel from one native
  parse; `Ceradoc::AsciiDoc.parse_included_with_core` parses an included
  fragment once into both layers and records the CoreModel in a parse
  cache that `Ceradoc.resolve_includes(..., parse_cache:)` reuses. This
  removes the duplicate parse of every included file when callers resolve
  both the format model and the CoreModel.
- External-reference lifecycle (#2173, #814): `Ceradoc.check_refs` and
  `Ceradoc.validate_refs` return a typed `Ceradoc::ExternalReferences::Report`
  of `Reference` nodes (include, embed, image, snippet, link, data) carrying
  source span, resolved path/URI, media type and lifecycle state (`unchecked`,
  `checked`, `validated`, `invalid`, `missing`). `ValidatorRegistry` hooks
  validators by media type (parameters stripped) or extension (with built-in
  YAML and JSON syntax validators), validator failures become structured
  diagnostics with optional repair instructions, and
  `realize`/`realize_all`/`internalize_all` internalize referenced content on
  demand. Validation results are cached as per-Ractor, clearable metadata
  without retaining asset bytes, and validation drops transient content after
  checking. `reference_from_edge`/`check_edge` build and validate nodes from
  `Reference::Edge`, including `CoreModel::Image#derive_edge`.
- Tree validation (#2173): `Ceradoc.validate(document, profiles:)` and
  `CoreModel::Base#validate` report duplicate ids, unresolved local
  cross-references, structural issues and registered profile diagnostics with
  source spans, returning diagnostics instead of raising on malformed input.
- Selagraph edition 5 model fill-in syntax (#781): map-valued fields
  (`key: { … }`, carried with a `map_value` flag), one-line groups,
  typed brace inline nodes (`{ type: … | … }`) and typed brace blocks
  (`{ type: … }`, one-line and multi-line) parse into typed model nodes
  (`ConfigEntry`, `TypedNode`, `TypedBlock`) and lift to the typed
  CoreModel nodes `TypedBlock`/`TypedEntry`/`TypedLine`/`TypedInline`
  (footnote and math formula typed nodes lift to `FootnoteElement` /
  `FootnoteReference` / `StemElement`). `ceradoc/spec/fixtures/selagraph/
  rice.sel` is synced to the edition 5 corpus and the Selagraph vectors
  are re-sealed.
- Selagraph LML document fill-in inside evaluation (#635): a typed
  section or typed block whose `type:` names a class of an imported LML
  schema is validated (`lml_validate`), filled (`lml_fill`) and
  materialized through the model's own mappings (`lml_materialize`,
  `options[:materialize_format]`, default `json`); constraint failures
  are `schema_violation` diagnostics and each valid instance is recorded
  on `EvaluationResult#materializations` (alias `#instances`) as a
  `Ceradoc::Selagraph::Materialization`. `ImportedSchema` retains the
  engine vocabulary table and resolves `class_name_for`.
- CoreModel document-profile labels (#783): the typed
  `document_profile` attribute is assigned after the parse → CoreModel
  transform by `Ceradoc::CoreModel::DocumentProfile.assign!` for
  AsciiDoc, Markdown and Selagraph (`bibliography`, `note`, `tip`,
  `warning`, `important`, `caution`, `example`, `scope`, `terms`,
  `clause`, `annex`, `foreword`, `introduction`, `preface`, `abstract`,
  `glossary`, `normref`, `acknowledgements`), rides the CoreModel
  JSON/YAML wire and the Mirror projection (`attrs.document_profile`),
  and survives CoreModel → syntax → CoreModel for expressible
  constructs.

- `ceradoc mcp` serves MCP resources and prompts alongside its tools (#766).
  `resources/list`, `resources/read` and `resources/templates/list` expose
  the format catalogue (`ceradoc://formats`), the reference docs pages
  (`ceradoc://docs/<page>`) and a local document parsed to its CoreModel
  (`ceradoc://document/<path>`, confined to the server's allowed roots), and
  `prompts/list` and `prompts/get` offer the `convert-document`,
  `review-diff` and `lint-and-fix` workflows. `initialize` advertises the
  `resources` and `prompts` capabilities.

- `ceradoc refs FILE...` (#762): a cross-reference, anchor, include and
  image integrity report over a document set. `Ceradoc::Refs.check(sources)`
  returns a typed lutaml `Ceradoc::Refs::Report` whose findings are
  `unresolved_xref`, `unresolved_include`, `duplicate_anchor` and
  `missing_image`, each carrying its kind, source document, source line,
  target and message. Anchors resolve across the same file, included files
  and the source graph; includes resolve with the same `IncludeResolver`
  rules as `ceradoc convert`; relative image paths follow the assembled
  document's root directory and `imagesdir`. The CLI adds `--format
  text|json` (findings grouped by document, or the typed JSON report) and
  `--exit-code` for CI gating. `xref:target[]` macros are read from prose
  alongside `<<anchor>>` nodes.
- Semantic document fingerprint: `Ceradoc.fingerprint` and
  `Ceradoc::Fingerprint` hash the canonical CoreModel tree (volatile position
  attributes removed) to a SHA-256 digest that is stable across formatting
  and, when the conversion is meaning-preserving, across formats. The CLI
  `ceradoc hash FILE...` prints `<fingerprint>  <path>` per file, or the
  typed `Ceradoc::Fingerprint::Report` JSON with `--format json` (#767).
- The language server navigates (`ceradoc lsp`, #764):
  `textDocument/definition` resolves the `<<anchor>>` / `xref:target[]`
  under the cursor to its anchor line in the same document, an included
  file or another open document; `textDocument/documentLink` makes
  `include::`, `image::` and local `link:` targets clickable;
  `textDocument/references` lists the xrefs pointing at an anchor across
  the workspace; `textDocument/prepareRename` and `textDocument/rename`
  rename an anchor and update its xrefs as a `WorkspaceEdit`; and
  `textDocument/codeAction` offers the formatter diff and any lint rule
  fix. `initialize` advertises `definitionProvider`, `documentLinkProvider`,
  `referencesProvider`, `renameProvider` (with `prepareProvider`) and
  `codeActionProvider`.

- `ceradoc serve` runs a dependency-free HTTP/1.1 JSON conversion API over
  Ruby's stdlib `TCPServer` (#765): `GET /formats`, `GET /version`,
  `GET /openapi.json` and `POST /convert`, `/parse`, `/lint`, `/fmt`,
  `/validate`, `/query`, `/diff`, `/fidelity`, each calling the same library
  operation as the CLI. Errors are JSON `{error: {code, message}}` with the
  proper status (400 invalid request, 401 missing or wrong bearer token, 422
  conversion refused); the server binds `127.0.0.1:9292` by default, takes
  `--host`, `--port` and `--token` (constant-time compare) and a 10 MiB
  request body limit. `/openapi.json` is an OpenAPI 3.1 description generated
  from the same endpoint and request-model definitions the server validates
  with.
- Selagraph is a model-authoring language with an interpretive mode. A
  preamble directive states the mode — `mode: markup` is the default, so every
  existing document stays valid and inert, with `{`, `(` and the tilde sigils
  as literal text — and `mode: interpretive` makes the document a program
  (#630).
- An interpretive document authors its own vocabulary:
  `module <name> { type … extends … { requires: …, allows: […], title: … }
  meta … { field: primitive }  fn …(params) -> result }`. A declared module is
  imported with the existing `use`, its types qualify as `<module>.<type>`, and
  a declared type is the schema a typed section is checked against, so adding
  semantics is writing a document rather than editing a schema file (#630).
- In interpretive mode `{ … }` is an expression over a node | list | scalar
  result algebra — path steps, the axes `this`, `parent`, `root`, `doc`,
  `types` and `modules`, predicates, comparisons and comprehensions — evaluated
  against an explicit immutable context stack (document → module → section →
  block → annotation) with lexical name resolution. An unresolved path yields a
  diagnostic instead of disappearing (#630).
- A document can inspect its own model (`types.available`, `modules.loaded`,
  `this.path`, `this.type`, `model.describe(<type>)`), derive content with
  `rule` blocks whose product is spliced as if authored, and state executable
  conformance with `assert <expression>`. A rule's `depth: <n>` slot bounds its
  own recursion (#630).
- `Ceradoc::Selagraph.evaluate(document_or_text, modules:, options:)` runs an
  interpretive document as a pure function of `(document, modules, options)`:
  the input model is never mutated and the result carries the derived document,
  the diagnostics and the assertion outcomes. Evaluation works in any Ractor
  (#630).
- `Ceradoc::Cache` is a content-addressed conversion cache keyed by the input
  bytes, source and target formats, normalized conversion options, the Ceradoc
  version and the sealed grammar artifact checksums of the formats involved.
  Entries live at `DIR/<2 hex>/<digest>.json` and are written atomically;
  `cache.fetch(key) { ... }` returns the cached value or computes, stores and
  returns it, with `#lookup`, `#store`, `#clear` and `#stats` beside it.
  `ceradoc convert --cache DIR` (single file and `--batch`) consults and
  populates the cache per document with byte-identical output, `--no-cache`
  disables it and `--stats` reports `hits`/`misses`/`size` on stderr (#763).

- Selagraph function bodies execute (module members and document-local `fn`
  declarations bind parameters, check arity/parameter/result types and bound
  recursion), and method-call and review-annotation arguments are evaluated in
  the caller's context while preserving their source spelling (#790, #791).
  Modules also drive the generic `Ceradoc::Validation` and `Ceradoc::Lint`
  subsystems through `Ceradoc::Selagraph.validate` / `.lint` and `SEL004`
  (#792).
- Mirror JSON/YAML can be read back into CoreModel and the typed Mirror node
  tree through `Ceradoc.parse(..., format: :mirror_json/:mirror_yaml)` and
  `Ceradoc::Mirror.parse` / `.parse_node`, with positioned
  `Ceradoc::Mirror::ParseError` diagnostics (#803).
- `Ceradoc::Conventions` provides a frozen, layered per-format syntax
  convention registry (with per-Ractor extensions, positioned diagnostics and
  shared defaults) wired through AsciiDoc, Markdown, HTML, LaTeX and
  reStructuredText conventions (#804).
- CoreModel `SectionElement#explicit_id` is `true` when the section id came
  from an authored block anchor (`[[id]]` / `[#id]`) and `nil` when Ceradoc
  generated it from the title and parent id.

### Fixed

- AsciiDoc definition-list items preserve their anchors (`[[id]]`) and inline
  definition markup (bold, links, xrefs, stems and inline images) through
  CoreModel parsing and serialization (#861).
- AsciiDoc footnotes accept bare macro keyword words (`deprecated`, `term`,
  `alt`, `admitted`, `preferred`, `domain`, `stem`, `latexmath`, `asciimath`)
  as plain text and balanced nested bracket content such as
  `span:requirement[shall not]` without truncating at the first `]`, keeping
  named footnote definitions and references in table cells intact (#869).
- AsciiDoc table cells parse nested inline markup across soft and blank
  line breaks, fold those line breaks in structured cell text so continuation
  lines stay paragraph text instead of re-parsing as lists, and keep
  constrained bold adjacent to an outer italic delimiter literal (#871).
- Main-Ractor CoreModel materialization skips the recursive
  pre-materialization walk (the core layer opts out through
  `Layer#prepare_on_main`; other layers and workers keep it) and
  `Ceradoc::CoreModel::NativeLayer` rich-wire stripping is copy-on-write,
  recovering the source-stage CPU cost of the #858 restore while keeping
  the same CoreModel wire and XML output (#864).
- `Ceradoc::Native::Materializer` runs the prepared nested-model walk and
  `Ceradoc::CoreModel::NativeLayer` strips DefinitionItem rich-wire fields
  on the main Ractor as well as on workers, restoring Markdown
  definition-list transforms and CoreModel JSON/YAML parity-vector byte
  equality (#858).
- AsciiDoc inline image targets keep non-ASCII paths instead of truncating
  at the first non-ASCII character: the inline image target accepts any
  character except whitespace and `[`, matching Asciidoctor's
  `InlineImageMacroRx`, so paths such as
  `Figure-017/Cubic_Bézier_curves_generated_by_the_v_operator.svg` parse
  whole in both `image:` and `image::` macros (#857).
- AsciiDoc table cells parse multiline inline content across soft line breaks,
  so constrained italic emphasis and hard line breaks that cross a newline —
  including after a preceding line — become formatted inline nodes, while a
  blank line still ends the run (#839).
- AsciiDoc listing and literal blocks close only on a fence run matching the
  opening delimiter length, per Asciidoctor semantics. A shorter or longer
  delimiter run inside a fence — for example a ten-dash separator inside a
  twelve-dash listing fence in a schema remark — remains block content
  instead of truncating the listing, covered by regression tests (#855).
- `Ceradoc::AsciiDoc.parse_included_with_core` keeps cell-relative
  `source_line` values for descendants of a `TableCell` unchanged when it
  removes the synthetic document title, so table-cell inline runs, nested
  list items and their subtrees match `parse_to_core` instead of being
  shifted and clamped by the two synthetic title lines.
- AsciiDoc table cell format specs parse `[colspan][.rowspan]` in order:
  `3.16+a` yields colspan 3 and rowspan 16, and `16+a` yields colspan 16
  with no rowspan, instead of reading the digits before `+` as a rowspan
  and dropping the colspan.
- AsciiDoc headings require whitespace after the `=` marker: a line such as
  `=TCM2_RC_VALUE` (for example a table cell whose text starts with `=`) is
  paragraph text with the leading `=` preserved, not a `HeaderElement` or
  `SectionElement`.
- AsciiDoc CoreModel parsing treats a whitespace-only line (spaces or tabs)
  inside a non-verbatim delimited block as a blank line, so the closing
  delimiter stays paired and the following section heading is no longer
  swallowed into the block.
- AsciiDoc CoreModel parsing reads consecutive block-anchor lines before a
  section heading without turning them into paragraphs, keeps the section,
  and uses the last anchor as its authored id.
- AsciiDoc serializer and model autoloads resolve against the core gem's
  own files instead of searching `$LOAD_PATH`, so the older `ceradoc-adoc`
  2.0.57 duplicate gem can no longer shadow the serializer tree and omit
  the `Inline::Macro` and `Inline::Citation` registrations.
- The deprecated `ceradoc-adoc` and `ceradoc-plugin-kotoshu` gemspecs are
  removed: the single `ceradoc` gem now ships the `ceradoc-adoc` compatibility
  entrypoint, the Kotoshu plugin library and the `ceradoc-kotoshu` executable.
- AsciiDoc CoreModel parsing keeps the enclosing section scope and its tail
  after block headers with attribute lists on both sides of a title, block
  delimiter lines with trailing whitespace, and list continuations separated
  from their item by blank lines; a standalone `+` line remains a paragraph
  instead of ending the section.
- reStructuredText table header rows survive serialization by honoring the
  table's `header_rows` count, and the `figure`/`image` `:alt:` option is
  written back (#793, #796).
- Selagraph term fields keep their authored order through the format model
  and the hub (#794), and blank lines inside delimited blocks are preserved
  (#795).
- HTML serialization no longer emits Ruby object representations for complex
  documents: comment lines render nothing, unmapped CoreModel nodes render
  their escaped display text, and unmapped title models resolve through
  display text (#797).
- AsciiDoc accepts an attribute list before a block title without folding the
  title into the preceding paragraph (#798), and verbatim `[source,lang]`
  style lists round-trip their language and residual positional attribute
  (#799).
- Markdown round-trips kramdown tab-after-marker lists (#800), `{::comment}`
  extension blocks (#801), and empty footnote-definition folds (#802).
- `roundtrip/known_failures.yml` is empty: the remaining AsciiDoc, Markdown
  and reStructuredText corpus cases now round-trip.

- AsciiDoc parsing of large documents no longer degrades quadratically
  inside delimited blocks: the paragraph-run boundary check now matches only
  a nested block's header and opening delimiter instead of parsing the whole
  nested block for every paragraph line. A 1.18 MB preprocessed ISO 10303-41
  document that stalled for more than 12 minutes of CPU now parses in about
  23 seconds, faster than the 3.0.47 baseline.

- The TypeScript model generator (`ceradoc/codegen/generate_models.rb`)
  emits declarations that resolve: a model-typed attribute references its
  layer-prefixed interface (`SelagraphAttribute`, `LatexMetadata`, ...), a
  layer without a wire discriminator (CHAM) emits no discriminator line, and
  `CERADOC_MODELS_OUT` / `CERADOC_TS_MODELS_OUT` point the generated Rust and
  TypeScript files at a checkout outside this repository.

- The Metanorma inline macros in AsciiDoc — `span:class[text]`,
  `term:name[display]`, `index:term[display]`, the term-designation macros
  `alt:`/`admitted:`/`deprecated:`/`domain:`/`preferred:`, `lang:code[text]`
  and `autonumber:type[text]` — become typed CoreModel inline elements
  (a span carrying its class attribute, a term reference, an index, a
  designation, a language wrapper and an autonumber marker) instead of
  staying literal paragraph text (#754).

- `[stem]` blocks take their notation from the block style/positional
  argument or the document `:stem:` attribute (default AsciiMath), and
  `[stem%unnumbered]` becomes a `StemBlock` that keeps its `%option`
  shorthand and residual block attributes instead of degrading to a
  `PassBlock` (#755).

- DOCX `parse_to_core` is deterministic for packages carrying an inline image
  or footnote reference: `OrderedContent#extract_plain_text` flattened those
  children through `Object#to_s`, embedding a heap address in the enclosing
  block's `content`. Every CoreModel child now flattens through its display
  text — `Image` its alt, `FootnoteReference` its `[^id]` marker — and the
  pinned engine matches (#745).

- AsciiDoc paragraphs and annotation blocks keep their block attribute lists
  on the CoreModel: `[example]`, `[%unnumbered]`, `[align=center]` and the
  compact `[#id.role]` header travel as `block_semantic_type` /
  `element_attributes`, a recognised structural style keeps its residual
  attributes (`[example,align=center]`), and reviewer annotations keep
  `reviewer`/`from`/`to`/`date` and re-emit the whole list on the round trip
  (#750; ceradoc/ceradoc-rs#62).

- The AsciiDoc model built from a CoreModel serializes again. A plain table
  cell run travels as a bare string on the from-Core wire, but
  `TableCell.content` was declared as a collection of models only, so
  `FromCoreModel.transform(core).to_json` raised
  `Lutaml::Model::IncorrectModelError` for the 23 sealed vectors that hold a
  table. The scalar is a declared polymorphic member of that collection now —
  the same shape `Paragraph`/`TextElement` content and the block `lines`
  collections already have — so every sealed vector serializes and loads back
  equal (#736).

- AsciiDoc bibliography entries keep their inline markup in the CoreModel.
  The parser flattened an entry's reference text to a string, so emphasis,
  links, code and spans were lost. `CoreModel::BibliographyEntry` now carries
  the typed inline runs as `children` (the same `TextContent` /
  `InlineElement` mixed content other nodes use) alongside the flattened
  `ref_text`, the AsciiDoc model keeps the runs in `content`, and parse →
  serialize → parse reproduces `_…_`, `*…*`, `` `…` ``, links and
  `[role]#…#` spans (#750).

- A Selagraph document opened with `= Title` no longer loses its body: the
  blocks the parser nests under the title are lifted to the document body, so a
  titled document reaches CoreModel — and every other format — intact (#626).
- A LaTeX list nested inside a list item converts instead of raising
  `NoMethodError`: the nested environment becomes a `ListBlock` in the canonical
  `nested_list` slot, and the item's own flat text is derived from its blocks
  (#626).
- LaTeX inline runs no longer reach Markdown and HTML as empty delimiters:
  `\textbf`, `\emph`, `\textit`, `\texttt`, `\underline`, `\sout` and `\href`
  carry their text in `content`, which is what those lanes render, so
  `\textbf{x}` is `**x**` and not `****`. The reverse direction reads the flat
  text of a lane that declares no children, so `*x*` written to LaTeX comes back
  as `\textbf{x}` and not `\textbf{}`. Selagraph styled runs carry their text
  the same way (#626).
- HTML `<strong>`/`<em>` carry their text in the canonical inline `content`
  field as well as `nested_elements`, so HTML → Markdown yields `**text**`
  instead of `****` and HTML → HTML keeps the text. The engine's
  `md_from_core` reads `content` and falls back to the structured subtree.
- Native Markdown parsing keeps nested lists nested (2-space and 4-space
  indentation, arbitrary depth) through the format model and CoreModel.
- AsciiDoc and Markdown parse and serialize the typed inline citation node via
  the `cite:[keys,locator=?,prefix=?,suffix=?]` macro; the pinned-engine
  `EngineDegradation` shims that degraded a citation to a cross-reference are
  deleted from both lanes.

### Changed

- Creating a `Context` no longer eagerly loads every built-in format module:
  built-in formats are registered on first format access (`get_format` loads
  only the requested format; `registered_formats`, `detect_format`, `lint`
  and the public `registry` load the catalog). Hook-only callers such as
  `Ceradoc::Hooks.register` and configuration setup no longer load
  DOCX/Uniword or other unused formats, cutting cold-start time for
  AsciiDoc-only callers.
- `require 'ceradoc'` no longer preloads Ractor worker dependencies (Docx,
  Uniword, HTML, Markdown, Cham, LaTeX, Selagraph and Mirror models and
  serializers); `Ceradoc::RactorSupport.preload_workers!` loads and seals
  them lazily immediately before the first Ractor worker is created.
- The feature matrix documents the Selagraph LML model-schema import as
  implemented (the engine's `lml_import` and the `Ceradoc::Native` LML entry
  points), links the edition 5 Selagraph specification series, and records
  that a document profile belongs to the Selagraph/Ceradoc layer and is
  consumed by Metanorma rather than being LutaML LML (#779).
- Refreshed the feature support matrix: the four runtimes, the parse lane each
  format runs on, per-feature columns for LaTeX, reStructuredText and
  Selagraph, and the limits of each format.
- Converted the tables in the feature matrix and the format reference pages to
  AsciiDoc table syntax; they were written in Markdown table syntax, which
  AsciiDoc renders as plain text.

## [3.0.26] - 2026-12-25

### Added

- Typed inline citation node in CoreModel
  (`Ceradoc::CoreModel::CitationElement`). A LaTeX `\cite` round-trips as
  `\cite` instead of becoming a cross-reference; AsciiDoc and Markdown cannot
  express a citation yet, so those lanes degrade one to the cross-reference
  they can write (#615, #619).
- The native materializer is format-agnostic: each format declares a
  `NATIVE_LAYER_REGISTRATION` beside its `FORMAT_REGISTRATION`, so adding a
  layer is a declaration rather than an edit to the materializer (#610, #618).

### Changed

- Removed the Metanorma model bridge, which now lives in the metanorma gem,
  together with its optional integration bundle, its CI lane and the release
  step that refreshed that bundle's lockfile (#606).
- Cleared 31 RuboCop todo entries for RSpec and Lint style (#604, #620).

## [3.0.25] - 2026-12-25

### Added

- LaTeX is typed and structural: a 210-line PARG grammar owns the preamble/body
  split, sectioning, environments, math, lists, floats and the tabular grid,
  and the model is one typed class per construct (37 of them). The parser is a
  capture-tree builder and shrank from 552 to 237 lines (#613).
- Selagraph is a first-class format: a 308-line PARG grammar, a typed model,
  and the two CoreModel transformers every format costs (#614).
- reStructuredText is a structural PARG grammar with a typed model — sections,
  transitions, directives, field lists, lists, block quotes, line blocks,
  doctest blocks, and grid and simple tables (#616).

### Changed

- Replaced the remaining hand-rolled model serialization with the mappings
  lutaml-model generates, and wrapped the bare strings that reached two
  Markdown model collections (#612).

## [3.0.24] - 2026-12-25

### Added

- Deep Ractor conformance: text, HTML, ODT, DOCX, OSCAL, and Mirror operations
  run in non-main Ractors; per-Ractor registries and frozen global tables.
- DOCX compatibility shim for the remaining rubyzip/Uniword dynamic-method and
  class-state gaps, so DOCX parse and model serialization work in workers.

### Changed

- Release hygiene refresh (#605).

## [3.0.23] - 2026-12-24

- Native-language markup normalization for CJK input (`markup_profile: :cjk`) (#81).

## [3.0.22] - 2026-12-24

- Completed CHAM support, the mixed-format information graph, snippet
  resolution, the LaTeX parser, and the ODT parser (#577, #576, #125, #86, #136).
- Published linux-gnu platform gems and refreshed the metanorma lock.

## [3.0.21] - 2026-12-24

- Fixed information-graph stats on header elements and Mirror definition-list
  inline markup (#592, #593).

## [3.0.20] - 2026-12-23

- Added the CoreModel needs/provides interface and structured xref arguments (#590).
- Added generic block objects for AsciiDoc and Markdown (#587, #588, #589).

## [3.0.19] - 2026-12-23

- Added CHAM and LaTeX parsing models, mixed-format graphs, and snippet resolution.
- Added the OSCAL catalog output format (#18).
- Mapped DOCX symbol-font PUA glyphs to Unicode (#514).
- Added precompiled platform gems and the native Rust parse/serialize lanes.

## [3.0.18] - 2026-12-17

- Consolidated the format gems into the single `ceradoc` gem.
- Migrated Ruby parsing and transforms to the native engine.

## [3.0.2]–[3.0.17] - 2026-11-26 – 2026-12-15

- Maintenance releases: dependency and engine pins, CI/platform fixes, and
  documentation refreshes.

## [3.0.1] - 2026-11-24

- Project renamed: Coradoc is now **Coridoc** (Cor, Latin: heart + I, interoperable + Doc, document).
  Repository moved to [github.com/coridoc/coridoc](https://github.com/coridoc/coridoc); website at
  [www.ceradoc.org](https://www.ceradoc.org).
- Gems republished under the new names — `coridoc` 3.0.0/3.0.1, `coridoc-adoc` 2.0.36/2.0.37,
  `coridoc-markdown` 1.0.15/1.0.16, `coridoc-html` 1.1.23/1.1.24, `coridoc-docx` 0.1.6/0.1.7,
  `coridoc-mirror` 0.1.11/0.1.12. Legacy `coradoc*` gems are frozen.
- Ruby namespace `Coradoc` -> `Coridoc`; CLI `coridoc`; environment variables `CORIDOC_*`.


## [0.3.0] - 2024-05-21

- Merge reverse_adoc into coradoc

## [0.1.0] - 2023-01-08

- Initial release
