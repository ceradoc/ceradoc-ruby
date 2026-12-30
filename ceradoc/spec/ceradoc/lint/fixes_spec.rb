# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ceradoc::Lint::Runner do
  describe '#fixes_text' do
    let(:rule_class) do
      Class.new(Ceradoc::Lint::Rule) do
        rule_id 'TEST764'
        applies_to :markdown

        def fixes(_document, _path)
          [Ceradoc::Lint::Fix.new(code: 'TEST764', line: 1, column: 0,
                                  length: 2, replacement: 'X',
                                  title: 'Replace the title')]
        end
      end
    end

    it 'collects the fixes a rule exposes over the parsed model' do
      context = Ceradoc::Context.new
      registry = Ceradoc::Lint::Registry.new.register(rule_class)
      runner = described_class.new(registry: registry, context: context)

      fixes = runner.fixes_text("# A\n", format: :markdown, anchor: 'doc.md')

      expect(fixes.length).to eq(1)
      expect(fixes.first).to be_a(Ceradoc::Lint::Fix)
      expect(fixes.first.code).to eq('TEST764')
      expect(fixes.first.replacement).to eq('X')
    end

    it 'offers no fix for a rule that exposes none' do
      rule = Ceradoc::AsciiDoc::Lint::DocumentTitle.new

      expect(rule.fixes(nil, 'doc.adoc')).to eq([])
    end
  end
end
