# Known-failure triage notes

`roundtrip/known_failures.yml` is empty: every case that was recorded here
has been fixed and retired, and the round-trip harness now requires every
corpus case to round-trip. The record below preserves the triage of the
retired cases.

Each former entry named its category, and each category was triaged
somewhere:

| Category | Meaning | Triaged in |
|---|---|---|
| `engine-independent:` | a source-fixture or policy case, not a parity defect | this page |
| `format defect:` | a loss in the format's own parse/serialize pair | the filed issue the reason references |
| `documented downgrade:` | a loss the format's limitations list already records | `docs/_references/feature-matrix.adoc` |

The `latex:`, `rst:` and `selagraph:` entries were added when those formats
joined the round-trip corpus and the sealed vector set (#631). Their defects
are filed as ceradoc/ceradoc-ruby#646 (LaTeX), #647 (reStructuredText) and
#648 (Selagraph); the Selagraph entries were retired when #648 was fixed, and
the LaTeX and RST cases are also sealed as expected downgrades in
`roundtrip/vectors/expected_downgrades.yml` — see`docs/_references/parity-vectors.adoc`.

The RST defects of ceradoc/ceradoc-ruby#647 are fixed: `rst:edge/empty` and
`rst:edge/blank-lines-only` now seal vectors, the enumerated-family,
grid-table-span, inline-escape and internal-target cases round-trip, and the
former `rst:` known failures (`directives.rst`, `document.rst`) were retired
when table header rows (#793) and image `:alt:` write-back (#796) landed.
The remaining RST entries in `expected_downgrades.yml` are format
limitations (simple tables normalize to grid; non-docinfo field lists become
definition lists), not round-trip failures.

The formerly `asciidoc:` and `markdown:` entries below were fixed source or
policy cases; each is recorded with the change that resolved it.

## asciidoc-metanorma-2018

Resolved in #798: `ceradoc/spec/fixtures/metanorma_org_posts/2018-12-05-intro-to-metanorma.adoc`
places a style attribute list before the block title (`.The author ...`) and
a second attribute list before the `image::` directive. The block header now
accepts attribute lists on both sides of the title, so the title attaches to
the image and the document round-trips.

## asciidoc-metanorma-2019

Resolved in #798: `ceradoc/spec/fixtures/metanorma_org_posts/2019-10-08-metanorma-with-latex-support-alpha.adoc`
uses the same block-title/attribute-list ordering, which now round-trips.

## asciidoc-syntax

Resolved in #799: `docs/_references/asciidoc-syntax.adoc` contains nested
listing fence sequences (`----` delimiters nested inside a four-dash block,
with stray closing delimiters) plus a `[source,asciidoc]` header on a `++++`
pass block. The serializer now restores the leading style positional for that
verbatim block, so its language and positional element attribute survive the
re-parse and the document round-trips.

## asciidoc-html-conversion

Resolved in #778: `docs/_tutorials/html-conversion.adoc` contains the same
malformed nested listing-fence pattern in tutorial code samples; the grammar
and serializer now round-trip it, so the case is no longer a known failure.

## asciidoc-markdown-serialization-spec

Resolved in #585: `docs/_references/markdown-serialization-spec.adoc`
contains AsciiDoc `[bibliography]` sections with bibliography-anchor list
lines (`* [[[commonmark,1]]] ...`); the grammar now parses those into
`Bibliography` / `BibliographyEntry` models and the document round-trips.

## markdown-mixed-list-tabs

Resolved in #800: the CoreModel transform aligns tab-after-marker list item
inline text with the item content, and the Markdown lane indents paragraph
continuation lines that would otherwise open a new block on re-parse.
The grammar and the sealed tab-marker vectors are unchanged.

## markdown-comment-extension

Resolved in #801: a kramdown `{::comment}` extension keeps its raw delimiter
on the CoreModel CommentBlock, so the Markdown lane emits the extension
again instead of applying the `suppress_comments` policy; CommentBlock nodes
without that delimiter are still suppressed by default.

## markdown-footnote-backlink-inline

Resolved in #802: the empty-footnote definitions are paragraphs whose
continuation lines were indented in source (`# A header`, `> blockquote`,
list markers). The Markdown lane re-indents paragraph continuation lines
that would otherwise open a block on re-parse, so the document round-trips.

## markdown-footnote-definitions

Resolved in #802: same paragraph continuation-line fix as
`markdown-footnote-backlink-inline`.
