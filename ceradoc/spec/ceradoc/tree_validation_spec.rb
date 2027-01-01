# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Ceradoc::TreeValidation' do
  it 'reports a duplicate id with source location and column' do
    text = <<~ADOC
      = Title

      [[dup]]
      == One

      [[dup]]
      == Two
    ADOC
    core = Ceradoc.parse(text, format: :asciidoc)

    report = core.validate(source: 'document.adoc', source_text: text)
    diagnostic = report.errors.find { |item| item.code == 'duplicate_id' }

    expect(diagnostic).not_to be_nil
    expect(diagnostic.element_id).to eq('dup')
    expect(diagnostic.line).to eq(6)
    expect(diagnostic.column).to eq(1)
    expect(diagnostic.source).to eq('document.adoc')
    expect(diagnostic.path).to include('SectionElement#dup')
  end

  it 'reports an unresolved local cross-reference' do
    text = "= Title\n\nSee <<missing>>.\n"
    core = Ceradoc.parse(text, format: :asciidoc)

    report = core.validate(source_text: text)
    diagnostic = report.errors.find { |item| item.code == 'unresolved_xref' }

    expect(diagnostic).not_to be_nil
    expect(diagnostic.message).to include('missing')
    expect(diagnostic.line).to eq(3)
    expect(diagnostic.column).to eq(5)
  end

  it 'runs registered profile validators and returns structured diagnostics' do
    Ceradoc::TreeValidation.reset_profiles!
    Ceradoc::TreeValidation.register_profile(:sample) do |document|
      Ceradoc::TreeValidation::Diagnostic.new(
        code: 'sample.rule', severity: 'warning',
        message: "document #{document.title.inspect} profile warning"
      )
    end
    core = Ceradoc.parse("= Title\n\nBody.\n", format: :asciidoc)

    report = core.validate(profiles: [:sample])
    warning = report.warnings.find { |item| item.code == 'sample.rule' }

    expect(warning).not_to be_nil
    expect(warning.severity).to eq('warning')
  ensure
    Ceradoc::TreeValidation.reset_profiles!
  end

  it 'reports malformed validation input instead of raising' do
    report = Ceradoc::TreeValidation.validate(nil)

    expect(report.ok?).to be(false)
    expect(report.errors.map(&:code)).to include('invalid_document')
  end
end
