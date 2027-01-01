# frozen_string_literal: true

# Ceradoc - Canonical Document Model and Transformation Hub
#
# Ceradoc provides a hub-and-spoke architecture for document transformations.
# The CoreModel serves as the canonical, format-agnostic representation,
# enabling transformations between AsciiDoc, HTML, Markdown, DOCX, and more.
#
# @example Converting between formats
#   require 'ceradoc'
#   html = Ceradoc.convert("# Hello", from: :markdown, to: :html)
#
# @example Parsing and serializing
#   doc = Ceradoc.parse("# Title\n\nContent", format: :markdown)
#   html = Ceradoc.serialize(doc, to: :html)
#
# @example File-based conversion
#   doc = Ceradoc.parse_file("input.md")
#   html = Ceradoc.convert_file("input.md", to: :html)
#
# @example Manipulating documents
#   doc = Ceradoc.parse(text, format: :asciidoc)
#   html = Ceradoc.serialize(doc, to: :html)
#
# @example Building documents programmatically
#   doc = Ceradoc.build do |d|
#     d.title = "My Document"
#     d.children << Ceradoc::CoreModel::ParagraphBlock.new(content: "Hello")
#   end
#   Ceradoc.serialize(doc, to: :html)

module Ceradoc
  autoload :Facade, "#{__dir__}/ceradoc/ceradoc"

  autoload :VERSION, "#{__dir__}/ceradoc/version"
  autoload :CLI, "#{__dir__}/ceradoc/cli"
  autoload :Visitor, "#{__dir__}/ceradoc/visitor"
  autoload :LinkRewriter, "#{__dir__}/ceradoc/link_rewriter"
  autoload :RelativePath, "#{__dir__}/ceradoc/relative_path"
  autoload :I18n, "#{__dir__}/ceradoc/i18n"

  autoload :Error, "#{__dir__}/ceradoc/errors"
  autoload :UnsupportedFormatError, "#{__dir__}/ceradoc/errors"
  autoload :Logger, "#{__dir__}/ceradoc/logger"
  autoload :Warnings, "#{__dir__}/ceradoc/warnings"
  autoload :Hooks, "#{__dir__}/ceradoc/hooks"
  autoload :Query, "#{__dir__}/ceradoc/query"
  autoload :Diff, "#{__dir__}/ceradoc/diff"
  autoload :Refs, "#{__dir__}/ceradoc/refs"
  autoload :ExternalReferences, "#{__dir__}/ceradoc/external_references"
  autoload :TreeValidation, "#{__dir__}/ceradoc/tree_validation"
  autoload :Fingerprint, "#{__dir__}/ceradoc/fingerprint"
  autoload :Fidelity, "#{__dir__}/ceradoc/fidelity"
  autoload :Validation, "#{__dir__}/ceradoc/validation"
  autoload :Configurable, "#{__dir__}/ceradoc/configurable"
  autoload :FormatModule, "#{__dir__}/ceradoc/format_module"
  autoload :Conventions, "#{__dir__}/ceradoc/conventions"
  autoload :CoreModel, "#{__dir__}/ceradoc/core_model"
  autoload :CitationSyntax, "#{__dir__}/ceradoc/citation_syntax"
  autoload :Registry, "#{__dir__}/ceradoc/registry"
  autoload :PerformanceRegression, "#{__dir__}/ceradoc/performance_regression"
  autoload :IncludeResolver, "#{__dir__}/ceradoc/include_resolver"
  autoload :IncludeSelectors, "#{__dir__}/ceradoc/include_selectors"
  autoload :ResolveIncludes, "#{__dir__}/ceradoc/resolve_includes"
  autoload :IncludeProvenance, "#{__dir__}/ceradoc/include_provenance"
  autoload :ResolveEmbeds, "#{__dir__}/ceradoc/resolve_embeds"
  autoload :ResolveSnippets, "#{__dir__}/ceradoc/resolve_snippets"
  autoload :SourceGraph, "#{__dir__}/ceradoc/source_graph"
  autoload :Incremental, "#{__dir__}/ceradoc/incremental"
  autoload :Cache, "#{__dir__}/ceradoc/cache"
  autoload :ParseCache, "#{__dir__}/ceradoc/parse_cache"
  autoload :Lint, "#{__dir__}/ceradoc/lint"
  autoload :Formatter, "#{__dir__}/ceradoc/formatter"
  autoload :Pipeline, "#{__dir__}/ceradoc/pipeline"
  autoload :FormatCatalog, "#{__dir__}/ceradoc/format_catalog"
  autoload :Introspection, "#{__dir__}/ceradoc/introspection"
  autoload :Dispatch, "#{__dir__}/ceradoc/dispatch"
  autoload :Reference, "#{__dir__}/ceradoc/reference"
  autoload :AsciiDoc, "#{__dir__}/ceradoc/asciidoc"
  autoload :Markdown, "#{__dir__}/ceradoc/markdown"
  autoload :Cham, "#{__dir__}/ceradoc/cham"
  autoload :NativeMarkup, "#{__dir__}/ceradoc/native_markup"
  autoload :Selagraph, "#{__dir__}/ceradoc/selagraph"
  autoload :Latex, "#{__dir__}/ceradoc/latex"
  autoload :Rst, "#{__dir__}/ceradoc/rst"
  autoload :Odt, "#{__dir__}/ceradoc/odt"
  autoload :Docx, "#{__dir__}/ceradoc/docx"
  autoload :Oscal, "#{__dir__}/ceradoc/oscal"
  autoload :Mirror, "#{__dir__}/ceradoc/mirror"
  autoload :Html, "#{__dir__}/ceradoc/html"
  autoload :Native, "#{__dir__}/ceradoc/native"
  autoload :RactorSupport, "#{__dir__}/ceradoc/ractor_support"
  autoload :Context, "#{__dir__}/ceradoc/context"
  autoload :Batch, "#{__dir__}/ceradoc/batch"
  autoload :Mcp, "#{__dir__}/ceradoc/mcp"
  autoload :Lsp, "#{__dir__}/ceradoc/lsp"
  autoload :Watch, "#{__dir__}/ceradoc/watch"
  autoload :Http, "#{__dir__}/ceradoc/http"

  extend Facade

  # Take ownership of the process warning stream before anything can emit
  # into it: a dependency's diagnostic notices obey Ceradoc's logging
  # severity rather than reaching stderr ({Ceradoc::Warnings}).
  Warnings.install!

  # Worker-Ractor dependencies are loaded lazily, immediately before the
  # first Ractor is created, so a plain `require 'ceradoc'` stays fast for
  # single-Ractor AsciiDoc callers and never preloads unused formats.
  RactorSupport.install_worker_preload_hook!
end
