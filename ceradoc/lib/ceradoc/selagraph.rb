# frozen_string_literal: true

module Ceradoc
  # Selagraph input/output format: PARG-backed parsing into a typed format
  # model, with conversion to any target format generic through CoreModel.
  #
  # Selagraph is the syntax whose design makes open-ended semantics native:
  # a document declares the vocabularies it consumes (`use iso-standard`),
  # configures them in-document, carries namespaced semantic types on its
  # blocks as data (`~~ Scope` + `type: iso-standard.section.scope`), and
  # reads structured metadata back through typed interpolation.
  #
  # A document that declares `mode: interpretive` is also a program: modules
  # are authored in the same syntax, `{ … }` evaluates against an explicit
  # context stack, `rule` blocks derive content, and `assert` states
  # executable conformance. Absent the directive the document is `markup` and
  # nothing evaluates. See {Selagraph.evaluate}.
  module Selagraph
    class Error < Ceradoc::Error; end
    class ParseError < Error; end

    autoload :Model, "#{__dir__}/selagraph/model"
    autoload :Parser, "#{__dir__}/selagraph/parser"
    autoload :Serializer, "#{__dir__}/selagraph/serializer"
    autoload :Transform, "#{__dir__}/selagraph/transform"
    # The declaration-list spelling, shared by the parser and serializer.
    autoload :DeclarationList, "#{__dir__}/selagraph/declaration_list"
    # The comma-separated head of an edition 5 typed brace form
    # (`type [, key: value]*`), shared by inline nodes and one-line blocks.
    autoload :TypedHead, "#{__dir__}/selagraph/typed_head"
    # The PSV cell format specifier, shared by the hub transforms.
    autoload :TableCellFormat, "#{__dir__}/selagraph/table_cell_format"
    # The canonical field lines of a term, shared by the serializer and hub.
    autoload :TermFields, "#{__dir__}/selagraph/term_fields"

    # Element-attribute name that carries a block's non-declaration block
    # attribute line (`[cols=…]`, `[appendix,obligation=normative]`, …)
    # verbatim through CoreModel, beside the typed declarations and fields.
    BLOCK_ATTRIBUTE_KEY = 'selagraph.block_attribute'

    # Interpretive evaluation: modes, authored modules, contexts,
    # expressions, introspection, rules and assertions.
    autoload :Expression, "#{__dir__}/selagraph/expression"
    autoload :Evaluator, "#{__dir__}/selagraph/evaluator"
    autoload :EvaluationResult, "#{__dir__}/selagraph/evaluation_result"
    # A filled model instance materialized through an imported LML schema.
    autoload :Materialization, "#{__dir__}/selagraph/materialization"
    autoload :Context, "#{__dir__}/selagraph/context"
    autoload :Value, "#{__dir__}/selagraph/value"
    autoload :Diagnostic, "#{__dir__}/selagraph/diagnostic"
    autoload :Assertion, "#{__dir__}/selagraph/assertion"
    autoload :Vocabulary, "#{__dir__}/selagraph/vocabulary"
    # Shared declared-type conformance check: evaluator diagnostics, the
    # generic Validation schema and the Lint rule all read this one checker.
    autoload :Conformance, "#{__dir__}/selagraph/conformance"
    # Structural parameter/result type matching for declared functions.
    autoload :TypeCheck, "#{__dir__}/selagraph/type_check"
    # Method-call / review-annotation argument evaluation.
    autoload :ArgumentEvaluator, "#{__dir__}/selagraph/argument_evaluator"
    # An LML model schema imported with `use <module> from "<path>"`.
    autoload :ImportedSchema, "#{__dir__}/selagraph/imported_schema"
    autoload :Tree, "#{__dir__}/selagraph/tree"
    # Lint rule set (#671): read by Context#lint through Lint::RULES.
    autoload :Lint, "#{__dir__}/selagraph/lint"

    class << self
      # Parse Selagraph text into the typed format model.
      def parse(text, **)
        Parser.parse(text)
      end

      # Evaluate an interpretive Selagraph document: a parsed model or the
      # source text. Returns an {EvaluationResult} — the derived document
      # alongside its diagnostics and assertion outcomes. A `markup`
      # document comes back untouched (nothing evaluates).
      def evaluate(document_or_text, modules: [], options: {})
        document = document_or_text.is_a?(Model::Document) ? document_or_text : parse(document_or_text)
        Evaluator.evaluate(document, modules: modules, options: options)
      end

      def parse_file(path, **)
        parse(File.read(path))
      end

      # Validate a Selagraph document (model or source) against the semantic
      # types its own `module` blocks and the supplied +modules+ declare,
      # through the generic {Ceradoc::Validation} subsystem. Returns a
      # {Ceradoc::Validation::Result}.
      def validate(document_or_text, modules: [])
        document = document_or_text.is_a?(Model::Document) ? document_or_text : parse(document_or_text)
        Vocabulary.for_document(document, modules: modules).validate(document)
      end

      # Lint a Selagraph document (model or source) with the declared module
      # vocabulary its own `module` blocks and the supplied +modules+
      # provide, through the generic {Ceradoc::Lint} subsystem. Returns the
      # {Ceradoc::Lint::Diagnostic} array.
      def lint(document_or_text, modules: [], anchor: 'document.sel', only: nil, except: nil)
        document = document_or_text.is_a?(Model::Document) ? document_or_text : parse(document_or_text)
        text = document_or_text.is_a?(Model::Document) ? serialize(document_or_text) : document_or_text.to_s
        vocabulary = Vocabulary.for_document(document, modules: modules)
        registry = Ceradoc::Lint::Registry.new
        Ceradoc::Selagraph::Lint.rules_for(vocabulary).each { |rule| registry.register(rule) }
        Ceradoc::Lint::Runner.new(format: :selagraph, registry: registry, only: only, except: except)
                             .run_text(text, format: :selagraph, anchor: anchor)
      end

      # Parse Selagraph text straight into CoreModel.
      def parse_to_core(text, **)
        Transform::ToCoreModel.transform(parse(text))
      end

      # Serialize to Selagraph text. The hub is CoreModel, so a CoreModel
      # document is bridged through {Transform::FromCoreModel} here at the
      # module boundary; {Serializer} itself only ever sees the Selagraph
      # model, which keeps the two concerns separate.
      def serialize(model, **)
        Serializer.new.serialize(format_model(model))
      end

      def handles_model?(model)
        model.is_a?(Ceradoc::Selagraph::Model::Document)
      end

      def to_core(model)
        Transform::ToCoreModel.transform(model)
      end

      def from_core_model(core)
        Transform::FromCoreModel.transform(core)
      end

      def preserves_unresolved_includes?
        false
      end

      # Canonical formatting (#671): the Selagraph model serialized
      # canonically, then the shared layout policy.
      def format(text)
        Formatter::Selagraph.call(text)
      end

      private

      def format_model(model)
        return model if handles_model?(model)

        Transform::FromCoreModel.transform(model)
      end
    end
  end
end

# Declarative registration read by Ceradoc::Context (see FormatCatalog).
module Ceradoc
  module Selagraph
    FORMAT_REGISTRATION = {
      name: :selagraph,
      aliases: %w[selagraph sel].freeze,
      extensions: %w[.sel].freeze
    }.freeze
  end
end

# Declarative registration read by Ceradoc::Native::Materializer (see
# Ceradoc::Native::LayerCatalog). Constants are named so the table stays
# pure data and each one loads on the Ractor that resolves the layer.
module Ceradoc
  module Selagraph
    NATIVE_LAYER_REGISTRATION = {
      name: :selagraph,
      root: 'Ceradoc::Selagraph::Model::Document',
      discriminator: 'model',
      nodes: 'Ceradoc::Selagraph::Model::TYPE_TO_CLASS'
    }.freeze
  end
end
