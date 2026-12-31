# frozen_string_literal: true

require 'spec_helper'

# Selagraph function bodies (ceradoc-ruby#790): `fn name(params) -> result
# { body }` declares a pure function; a call binds the parameters and
# evaluates the body under the recursion depth budget.
RSpec.describe 'Selagraph functions' do
  def evaluate(source, **options)
    Ceradoc::Selagraph.evaluate(source, **options)
  end

  def serialize(document)
    Ceradoc::Selagraph::Serializer.serialize(document)
  end

  def functions(document)
    Ceradoc::Selagraph::Tree.collect(document, Ceradoc::Selagraph::Model::FunctionDeclaration)
  end

  describe 'the declaration' do
    it 'parses an inline body into the expression AST' do
      source = "module m {\n  fn double(x: number) -> number { x }\n}\n"
      function = Ceradoc::Selagraph.parse(source).blocks.first.functions.first

      expect(function).to be_a(Ceradoc::Selagraph::Model::FunctionDeclaration)
      expect(function.name).to eq('double')
      expect(function.body?).to be(true)
      expect(function.multiline).to be(false)
      expect(function.source).to eq('x')
      expect(function.expressions.size).to eq(1)
      expect(function.expressions.first).to be_a(Ceradoc::Selagraph::Model::PathExpression)
    end

    it 'parses a block body, one expression per line' do
      source = <<~SEL
        module m {
          fn total(s: string) -> number {
            count(sections)
          }
        }
      SEL
      function = Ceradoc::Selagraph.parse(source).blocks.first.functions.first

      expect(function.multiline).to be(true)
      expect(function.source).to eq('count(sections)')
      expect(function.expressions.first).to be_a(Ceradoc::Selagraph::Model::CallExpression)
    end

    it 'parses a document-local top-level function' do
      source = "fn clause_count(s: iso-standard.section) -> number {\n  count(sections)\n}\n"
      function = Ceradoc::Selagraph.parse(source).blocks.first

      expect(function).to be_a(Ceradoc::Selagraph::Model::FunctionDeclaration)
      expect(function.name).to eq('clause_count')
      expect(function.params.first.name).to eq('s')
      expect(function.result).to eq('number')
      expect(function.expressions.size).to eq(1)
    end

    it 'keeps a signature-only declaration without a body' do
      source = "module m {\n  fn boilerplate(only: below|above) -> block\n}\n"
      function = Ceradoc::Selagraph.parse(source).blocks.first.functions.first

      expect(function.body?).to be(false)
      expect(function.source).to be_nil
      expect(function.expressions).to eq([])
    end

    it 'round-trips a module with an inline and a block body' do
      source = <<~SEL
        module m {
          fn double(x: number) -> number { x }
          fn total(s: string) -> number {
            count(sections)
          }
        }
      SEL

      expect(serialize(Ceradoc::Selagraph.parse(source))).to eq(source)
    end

    it 'round-trips a top-level function through the serializer' do
      source = "fn total(s: string) -> number {\n  count(sections)\n}\n"

      expect(serialize(Ceradoc::Selagraph.parse(source))).to eq(source)
    end

    it 'round-trips a function body through JSON with the expressions restored' do
      source = "fn double(x: number) -> number { x }\n"
      document = Ceradoc::Selagraph.parse(source)
      reloaded = Ceradoc::Selagraph::Model::Document.from_json(document.to_json)
      function = reloaded.blocks.first

      expect(function.source).to eq('x')
      expect(function.expressions.first).to be_a(Ceradoc::Selagraph::Model::PathExpression)
    end

    it 'round-trips a function body through CoreModel' do
      source = "mode: interpretive\n\nfn total(s: string) -> number {\n  count(sections)\n}\n"
      core = Ceradoc::Selagraph.parse_to_core(source)
      rebuilt = Ceradoc.serialize(core, to: :selagraph)
      function = functions(Ceradoc::Selagraph.parse(rebuilt)).first

      expect(rebuilt).to include('fn total(s: string) -> number {')
      expect(rebuilt).to include('count(sections)')
      expect(function.source).to eq('count(sections)')
    end
  end

  describe 'calls' do
    let(:source) do
      <<~SEL
        mode: interpretive

        module m {
          fn double(x: number) -> number { x }
          fn total(s: string) -> number {
            count(sections)
          }
        }

        ~~ Scope

        Values are { m.double(7) } and { m.total("s") }.
      SEL
    end

    it 'binds the parameters and evaluates the body' do
      result = evaluate(source)

      expect(result.diagnostics).to eq([])
      expect(serialize(result.document)).to include('Values are 7 and 1.')
    end

    it 'calls a document-local function by its bare name' do
      text = <<~SEL
        mode: interpretive

        fn total(s: string) -> number {
          count(sections)
        }

        ~~ Scope

        There are { total("s") } sections.
      SEL
      result = evaluate(text)

      expect(result.diagnostics).to eq([])
      expect(serialize(result.document)).to include('There are 1 sections.')
    end

    it 'returns the last expression of a block body' do
      text = <<~SEL
        mode: interpretive

        fn pick(n: number) -> number {
          n
          count(sections)
        }

        ~~ Scope

        Picked { pick(5) }.
      SEL
      result = evaluate(text)

      expect(result.diagnostics).to eq([])
      expect(serialize(result.document)).to include('Picked 1.')
    end

    it 'is pure: evaluating a document twice yields the same result' do
      first = evaluate(source)
      second = evaluate(source)

      expect(serialize(second.document)).to eq(serialize(first.document))
      expect(second.diagnostics).to eq(first.diagnostics)
    end
  end

  describe 'diagnostics' do
    it 'reports a call to an undeclared function' do
      result = evaluate("mode: interpretive\n\n~~ Scope\n\n{ missing(1) }\n")

      expect(result.diagnostics.map(&:code)).to eq([:unknown_function])
    end

    it 'reports a signature-only declaration as an unknown function' do
      text = <<~SEL
        mode: interpretive

        module m {
          fn boilerplate(only: below|above) -> block
        }

        ~~ Scope

        { m.boilerplate("below") }
      SEL
      result = evaluate(text)

      expect(result.diagnostics.map(&:code)).to eq([:unknown_function])
      expect(result.diagnostics.first.message).to include('m.boilerplate')
    end

    it 'reports a wrong arity without running the body' do
      text = <<~SEL
        mode: interpretive

        module m {
          fn one(x: number) -> number { x }
        }

        ~~ Scope

        { m.one() }
        { m.one(1, 2) }
      SEL
      result = evaluate(text)

      expect(result.diagnostics.map(&:code)).to eq(%i[arity_mismatch arity_mismatch])
      expect(result.diagnostics.first.message).to include('expects 1 argument')
    end

    it 'reports an argument of the wrong type' do
      text = <<~SEL
        mode: interpretive

        module m {
          fn one(x: number) -> number { x }
        }

        ~~ Scope

        { m.one("text") }
      SEL
      result = evaluate(text)

      expect(result.diagnostics.map(&:code)).to include(:argument_type_mismatch)
      expect(result.diagnostics.first.message).to include('argument x')
    end

    it 'reports a body whose value does not match the declared result type' do
      text = <<~SEL
        mode: interpretive

        module m {
          fn one(x: number) -> number { "text" }
        }

        ~~ Scope

        { m.one(1) }
      SEL
      result = evaluate(text)

      expect(result.diagnostics.map(&:code)).to eq([:result_type_mismatch])
      expect(result.diagnostics.first.message).to include('must return number')
    end

    it 'bounds recursive calls by the depth budget' do
      text = <<~SEL
        mode: interpretive

        module m {
          fn forever(x: number) -> number { m.forever(x) }
        }

        ~~ Scope

        { m.forever(1) }
      SEL
      result = evaluate(text, options: { max_depth: 4 })

      expect(result.diagnostics.map(&:code)).to eq([:recursion_depth_exceeded])
      expect(result.diagnostics.first.message)
        .to eq('function forever recursion depth bound (4) exceeded')
    end
  end
end
