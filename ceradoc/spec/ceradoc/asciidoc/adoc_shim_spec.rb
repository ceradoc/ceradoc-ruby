# frozen_string_literal: true

require 'spec_helper'

# AsciiDoc support, including the legacy `require 'ceradoc-adoc'`
# entrypoint, ships inside the single `ceradoc` gem. No separate
# ceradoc-adoc gem is built or published.
RSpec.describe 'ceradoc-adoc compatibility in the ceradoc gem' do
  let(:spec) do
    Gem::Specification.load(
      File.expand_path('../../../ceradoc.gemspec', __dir__)
    )
  end

  it 'ships the AsciiDoc compatibility entrypoint in the ceradoc gem' do
    expect(spec.name).to eq('ceradoc')
    expect(spec.files).to include('lib/ceradoc-adoc.rb')
  end

  it 'leaves no separate ceradoc-adoc gemspec' do
    expect(Dir.glob(File.expand_path('../../../../ceradoc-adoc/*.gemspec', __dir__))).to be_empty
  end

  it 'loads the AsciiDoc namespace from ceradoc' do
    require 'ceradoc-adoc'

    expect(defined?(Ceradoc::AsciiDoc)).to eq('constant')
  end
end
