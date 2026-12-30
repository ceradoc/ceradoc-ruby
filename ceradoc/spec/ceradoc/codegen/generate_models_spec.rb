# frozen_string_literal: true

require 'spec_helper'
require 'open3'
require 'tmpdir'

RSpec.describe 'Cross-runtime model generator' do
  root = File.expand_path('../../../..', __dir__)

  def generate(root, dir)
    env = {
      'BUNDLE_GEMFILE' => File.join(root, 'Gemfile'),
      'CERADOC_MODELS_OUT' => File.join(dir, 'src', 'models_gen'),
      'CERADOC_TS_MODELS_OUT' => File.join(dir, 'ts', 'models_gen.d.ts')
    }
    out, status = Open3.capture2e(env, RbConfig.ruby, '-rbundler/setup',
                                  File.join(root, 'ceradoc/codegen/generate_models.rb'), chdir: root)
    raise "generate_models.rb failed: #{out}" unless status.success?

    File.read(File.join(dir, 'ts', 'models_gen.d.ts'))
  end

  it 'emits TypeScript declarations for every layer that reference defined types' do
    Dir.mktmpdir do |dir|
      ts = generate(root, dir)

      %w[Core Adoc Md Latex Selagraph Rst Cham].each do |prefix|
        expect(ts).to include("export type #{prefix}Model =")
      end
      # A model-typed attribute carries its layer prefix, and a layer with no
      # wire discriminator (CHAM) emits no discriminator line.
      expect(ts).to include('declarations: SelagraphAttribute[] | null;')
      expect(ts).to include('metadata?: LatexMetadata | null;')
      expect(ts).not_to match(/^\s+: /)

      defined = ts.scan(/^export (?:interface|type) (\w+)/).flatten
      builtin = %w[string number boolean unknown null]
      fields = ts.scan(/^\s{2}\w+\??: (.+);$/).flatten.map { |type| type.gsub(/"[^"]*"/, '') }
      references = fields.flat_map { |type| type.scan(/\w+/) }
      expect(references.uniq - defined - builtin).to be_empty
    end
  end
end
