# frozen_string_literal: true

require 'lutaml/model'

# Ceradoc - A hub-and-spoke document transformation library
#
# Ceradoc provides a unified document model (CoreModel) and transformation
# infrastructure for converting between document formats such as AsciiDoc,
# HTML, and Markdown.
#
# ## Architecture
#
# Ceradoc uses a hub-and-spoke architecture where CoreModel acts as the
# canonical document representation. Each format (AsciiDoc, HTML, Markdown)
# has its own model and transformers to/from CoreModel.
#
# ```
# Source Format → Source Model → CoreModel → Target Model → Target Format
# ```
#
# Every operation runs on a {Ceradoc::Context}, which owns the format
# registry, hooks, configuration and lint rules. The module-level API uses
# a default Context per Ractor ({Ceradoc.context}); pass `context:` or
# hold your own Context for isolated state.
#
# ## Quick Start
#
# @example Parsing documents
#   require 'ceradoc'
#
#   # Parse AsciiDoc to CoreModel
#   doc = Ceradoc.parse("= Title\n\nContent", format: :asciidoc)
#
# @example Converting between formats
#   # Convert AsciiDoc to HTML
#   html = Ceradoc.convert(adoc_text, from: :asciidoc, to: :html)
#
#   # Convert Markdown to AsciiDoc
#   adoc = Ceradoc.convert(md_text, from: :markdown, to: :asciidoc)
#
# @example Using the hooks system
#   Ceradoc::Hooks.register(:before_parse) do |content, format:|
#     puts "Parsing #{format} document..."
#     content
#   end
#
# @example Working inside a Ractor
#   Ractor.new do
#     Ceradoc.parse("# Title", format: :markdown) # its own default Context
#   end
#
# @see Ceradoc::Context The operating environment (formats, hooks, config)
# @see Ceradoc::CoreModel The canonical document model
# @see Ceradoc::Hooks Plugin lifecycle hooks system
# @see Ceradoc::FormatModule Interface contract for format modules
#
module Ceradoc
  # Base error class - defined in errors.rb
  # @see Ceradoc::Error Base error class
  # @see Ceradoc::ParseError Parsing errors with source context
  # @see Ceradoc::ValidationError Document validation errors
  # @see Ceradoc::TransformationError Model transformation errors
  # @see Ceradoc::UnsupportedFormatError Unsupported format errors

  # Facade module extended onto Ceradoc by lib/ceradoc.rb.
  module Facade
    # The default Context of the current Ractor, created on first use.
    #
    # @return [Ceradoc::Context]
    def context
      RactorSupport.fetch(:ceradoc_default_context) { Context.new }
    end

    # ---- Pipeline (delegates to Pipeline) ----

    def parse(text, format:, context: Ceradoc.context, **) = Pipeline.parse(text, format: format, context: context, **)

    def resolve_includes(document, context: Ceradoc.context, **) = Pipeline.resolve_includes(document, context: context, **)

    def resolve_embeds(document, context: Ceradoc.context, **) = Pipeline.resolve_embeds(document, context: context, **)

    def resolve_snippets(document, context: Ceradoc.context, **) = Pipeline.resolve_snippets(document, context: context, **)

    def information_graph(document, **) = Pipeline.information_graph(document, **)

    def resolve_references(document, **) = Pipeline.resolve_references(document, **)

    def rewrite_links(...) = Pipeline.rewrite_links(...)

    def convert(text, context: Ceradoc.context, **) = Pipeline.convert(text, context: context, **)

    def to_core(model, context: Ceradoc.context) = Pipeline.to_core(model, context: context)

    def serialize(model, context: Ceradoc.context, **) = Pipeline.serialize(model, context: context, **)

    def build(...) = Pipeline.build(...)

    def parse_file(path, context: Ceradoc.context, **) = Pipeline.parse_file(path, context: context, **)

    def convert_file(path, context: Ceradoc.context, **) = Pipeline.convert_file(path, context: context, **)

    # Compare two documents semantically, at the CoreModel level (#707).
    # Each side may be a CoreModel, source text (with from_a/from_b) or a
    # file path. See Ceradoc::Diff.
    def diff(old_document, new_document, from_a: nil, from_b: nil, context: Ceradoc.context)
      Diff.compare(old_document, new_document, from_a: from_a, from_b: from_b, context: context)
    end

    # Check a document set for cross-reference, anchor, include and image
    # integrity (#762). See Ceradoc::Refs.
    def refs(sources, **) = Refs.check(sources, **)

    # External-reference lifecycle (#2173): check existence/readability,
    # validate with pluggable validators, and opt-in content realization.
    def check_refs(sources, **) = ExternalReferences.check(sources, **)

    def validate_refs(sources, **) = ExternalReferences.validate(sources, **)

    def manifest(sources, **) = ExternalReferences.manifest(sources, **)

    def realize_all(report) = ExternalReferences.realize_all(report)

    # Tree/model validation over a CoreModel document (#2173).
    def validate(document, **) = TreeValidation.validate(document, **)

    # The semantic fingerprint of a document (#767): a SHA-256 digest of the
    # CoreModel tree, stable across formatting and (when the conversion is
    # meaning-preserving) across formats. Each input may be a CoreModel,
    # source text (with from:) or a file path. See Ceradoc::Fingerprint.
    def fingerprint(source_or_core, from: nil, context: Ceradoc.context)
      Fingerprint.of(source_or_core, from: from, context: context)
    end

    # ---- Formats (delegates to the Context) ----

    def registry = context.registry

    def register_format(format_name, format_module, context: Ceradoc.context, **)
      context.register_format(format_name, format_module, **)
    end

    def get_format(format_name, context: Ceradoc.context) = context.get_format(format_name)

    def registered_formats = context.registered_formats

    def detect_format(filename) = context.detect_format(filename)

    def binary_format?(format) = context.binary_format?(format)

    def normalize_format(name) = context.normalize_format(name)

    def serialize_format?(format) = context.serialize_format?(format)

    def parse_format?(format) = context.parse_format?(format)

    def format_capabilities = context.capabilities

    def resolve_output_format(output_file, **) = context.resolve_output_format(output_file, **)

    # ---- Configuration (delegates to Configurable) ----

    def config = Configurable.configuration

    def configure(&) = Configurable.configure(&)

    # ---- Introspection (delegates to Introspection) ----

    def file_info(path) = Introspection.file_info(path)

    def validate_file(path, **) = Introspection.validate_file(path, **)

    def document_stats(doc) = Introspection.document_stats(doc)

    def describe_element(elem) = Introspection.describe_element(elem)

    # ---- Utilities that stay on the top-level façade ----

    # Strip unicode whitespace from the edges of a string.
    #
    # `\A` and `\z` anchor the string, not a line: every interior line keeps
    # the indentation it carries, so a wrapped table-cell paragraph
    # round-trips unchanged. (`^`/`$` are line anchors in Ruby and ate the
    # first continuation line's indentation — lossy, and a re-parse then
    # changed the CoreModel.)
    #
    # @param string [String] the string to strip
    # @param only [Symbol, nil] what to strip: :begin, :end, or nil for both
    # @return [String] the stripped string
    def strip_unicode(string, only: nil)
      return string if string.nil?

      case only
      when :begin
        string.sub(/\A\p{Zs}+/, '')
      when :end
        string.sub(/\p{Zs}+\z/, '')
      else
        string.sub(/\A\p{Zs}+/, '').sub(/\p{Zs}+\z/, '')
      end
    end
  end
end

# Format gems declare their registration in a frozen FORMAT_REGISTRATION
# constant; Ceradoc::Context registers every built-in format from those
# declarations (see FormatCatalog). No format mutates shared state at
# load time.
