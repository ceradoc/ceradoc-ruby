# frozen_string_literal: true

require 'spec_helper'

# Module-driven Validation and Lint (ceradoc-ruby#792): a declared module is
# the schema the generic Ceradoc::Validation and Ceradoc::Lint subsystems
# check a Selagraph document against, not only the interpreter's internal
# pass.
RSpec.describe 'Selagraph declared module conformance' do
  let(:module_source) do
    <<~SEL
      module iso-standard {
        type clause extends section { requires: title, allows: [paragraph] }
        meta identifier { docnumber: string }
      }
    SEL
  end

  let(:conforming_source) do
    <<~SEL
      use iso-standard

      ~~ Scope
      type: iso-standard.clause

      Body.
    SEL
  end

  let(:violating_source) do
    <<~SEL
      use iso-standard

      ~~ Scope
      type: iso-standard.clause

      Body.

      * one
    SEL
  end

  def vocabulary_for(source)
    Ceradoc::Selagraph::Vocabulary.for_document(Ceradoc::Selagraph.parse(source),
                                                modules: [module_source])
  end

  describe 'the declared module vocabulary' do
    it 'exposes the meta groups of a supplied module' do
      vocabulary = vocabulary_for(conforming_source)

      expect(vocabulary.type?('iso-standard.clause')).to be(true)
      expect(vocabulary.meta_groups).to eq('iso-standard.identifier' => ['docnumber'])
    end

    it 'stays frozen and shareable with meta entries' do
      vocabulary = vocabulary_for(conforming_source)

      expect(vocabulary).to be_frozen
      expect(Ractor.shareable?(vocabulary)).to be(true)
    end
  end

  describe 'the Validation schema' do
    it 'accepts a document conforming to the declared types' do
      document = Ceradoc::Selagraph.parse(conforming_source)

      expect(vocabulary_for(conforming_source).validate(document)).to be_valid
    end

    it 'reports content the declared type does not allow' do
      document = Ceradoc::Selagraph.parse(violating_source)
      result = vocabulary_for(violating_source).validate(document)

      expect(result).to be_a(Ceradoc::Validation::Result)
      expect(result).not_to be_valid
      expect(result.errors.first).to be_a(Ceradoc::Validation::Error)
      expect(result.errors.first.code).to eq(:schema_violation)
      expect(result.errors.map(&:message))
        .to include('iso-standard.clause does not allow list')
    end

    it 'reports a missing required title' do
      text = "use iso-standard\n\n~~\ntype: iso-standard.clause\n\nBody.\n"
      result = vocabulary_for(text).validate(Ceradoc::Selagraph.parse(text))

      expect(result.errors.map(&:message))
        .to include('iso-standard.clause requires a title')
    end

    it 'drives the generic Validation default schema' do
      document = Ceradoc::Selagraph.parse(violating_source)
      previous = Ceradoc::Validation.default_schema
      begin
        Ceradoc::Validation.default_schema = vocabulary_for(violating_source).validation_schema
        result = Ceradoc::Validation.validate(document)

        expect(result).not_to be_valid
        expect(result.errors.map(&:message))
          .to include('iso-standard.clause does not allow list')
      ensure
        Ceradoc::Validation.default_schema = previous
      end
    end

    it 'is reachable through Ceradoc::Selagraph.validate' do
      result = Ceradoc::Selagraph.validate(violating_source, modules: [module_source])

      expect(result).to be_a(Ceradoc::Validation::Result)
      expect(result.errors.map(&:message))
        .to include('iso-standard.clause does not allow list')
    end
  end

  describe 'the Lint rule set' do
    it 'runs the declared-module rules through Ceradoc::Lint::Runner' do
      diagnostics = Ceradoc::Selagraph.lint(
        "use iso-standard\n\n~~ Scope\ntype: iso-standard.clause\n\n{ iso-standard.meta.identifier.docnumber }\n",
        modules: [module_source], anchor: 'doc.sel'
      )

      expect(diagnostics).to be_empty
    end

    it 'reports content the declared type does not allow as SEL004' do
      diagnostics = Ceradoc::Selagraph.lint(violating_source, modules: [module_source],
                                                              anchor: 'doc.sel')

      expect(diagnostics.map(&:code)).to include('SEL004')
      expect(diagnostics.find { |d| d.code == 'SEL004' }.message)
        .to eq('iso-standard.clause does not allow list')
      expect(diagnostics.map(&:anchor).uniq).to eq(['doc.sel'])
    end

    it 'reports types an externally declared module does not declare' do
      text = "use iso-standard\n\n~~ Scope\ntype: iso-standard.nope\n"
      diagnostics = Ceradoc::Selagraph.lint(text, modules: [module_source], anchor: 'doc.sel')

      expect(diagnostics.map(&:code)).to include('SEL001')
    end

    it 'resolves interpolations against a supplied module' do
      text = "use iso-standard\n\nValue { iso-standard.meta.identifier.nope }.\n"
      diagnostics = Ceradoc::Selagraph.lint(text, modules: [module_source], anchor: 'doc.sel')

      expect(diagnostics.map(&:code)).to eq(['SEL003'])
    end

    it 'binds rule instances to the vocabulary for the shared registry' do
      vocabulary = vocabulary_for(violating_source)
      registry = Ceradoc::Lint::Registry.new
      Ceradoc::Selagraph::Lint.rules_for(vocabulary).each { |rule| registry.register(rule) }

      expect(registry.rule_ids(:selagraph))
        .to contain_exactly('SEL001', 'SEL002', 'SEL003', 'SEL004')
    end

    it 'reports SEL004 through the default lint run when the document declares the module' do
      text = "#{module_source}\n~~ Scope\ntype: iso-standard.clause\n\nBody.\n\n* one\n"
      diagnostics = Ceradoc::Lint.run_text(text, format: :selagraph, anchor: 'doc.sel')

      expect(diagnostics.map(&:code)).to include('SEL004')
    end
  end
end
