# frozen_string_literal: true

require 'spec_helper'

# The deprecated ceradoc-adoc gem is a shim over the consolidated ceradoc gem.
# Its dependency floor must keep bundles from resolving old ceradoc releases
# whose AsciiDoc frontend predates the fixed bibliography serializers.
RSpec.describe 'ceradoc-adoc shim gem' do
  let(:spec) do
    Gem::Specification.load(
      File.expand_path('../../../ceradoc-adoc.gemspec', __dir__)
    )
  end

  it 'requires a ceradoc release that ships the fixed AsciiDoc frontend' do
    dependency = spec.dependencies.find { |item| item.name == 'ceradoc' }

    expect(dependency).not_to be_nil
    expect(dependency.requirement).to be_satisfied_by(Gem::Version.new('3.0.23'))
    expect(dependency.requirement).not_to be_satisfied_by(Gem::Version.new('3.0.18'))
    expect(spec.files).to include('lib/ceradoc-adoc.rb')
  end

  it 'loads the AsciiDoc namespace from ceradoc' do
    require 'ceradoc-adoc'

    expect(defined?(Ceradoc::AsciiDoc)).to eq('constant')
  end
end
