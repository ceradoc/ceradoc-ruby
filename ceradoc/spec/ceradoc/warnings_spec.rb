# frozen_string_literal: true

# These examples pin Ceradoc's warning policy, not a workaround for one
# dependency release. The routing was introduced while lutaml 0.12.52 warned
# on every model instantiation (52,608 stderr lines over one suite run); the
# volume is fixed upstream — 0.12.53 hydrates render_default plans on the
# fused lane again and warns once per (model, format, reason), and the
# declared floor (0.12.55) carries that fix — so a whole-suite run now emits
# a handful of these notices. The policy stays: a stamped dependency notice
# is a dependency diagnostic, filed at the caller's configured severity at
# any rate.
RSpec.describe 'Ceradoc warning routing' do
  let(:fallback_notice) do
    '[Lutaml::Model] native KV fallback for Ceradoc::CoreModel::TextContent ' \
      "(hash); falling back to the Ruby lane: hydrated node must be a Hash\n"
  end
  let(:ceradoc_notice) { "[Ceradoc] Warning: Include file not found: no.adoc\n" }

  around do |example|
    Ceradoc::Configurable.reset_configuration!
    example.run
    Ceradoc::Configurable.reset_configuration!
  end

  describe 'Ceradoc::Warnings.install!' do
    it 'owns Warning.warn for the process' do
      expect(Ceradoc::Warnings).to be_installed
    end

    it 'is idempotent' do
      expect { 2.times { Ceradoc::Warnings.install! } }
        .not_to(change { Warning.singleton_class.ancestors.count })
    end
  end

  describe 'a stamped dependency notice' do
    it 'is demoted below the default logging level' do
      expect { Warning.warn(fallback_notice) }.not_to output.to_stderr
    end

    it 'reaches the configured logging output at :debug' do
      io = StringIO.new
      Ceradoc.configure { |config| config.logging.level = :debug }
      Ceradoc.configure { |config| config.logging.output = io }

      Warning.warn(fallback_notice)

      expect(io.string).to include('native KV fallback')
    end

    it 'is demoted again when the level is raised' do
      io = StringIO.new
      Ceradoc.configure { |config| config.logging.output = io }
      Ceradoc.configure { |config| config.logging.level = :warn }

      Warning.warn(fallback_notice)

      expect(io.string).to be_empty
    end
  end

  describe "Ceradoc's own notices" do
    it 'still reach stderr at the default level' do
      expect { Warning.warn(ceradoc_notice) }
        .to output(ceradoc_notice).to_stderr
    end

    it 'still reach stderr when the level is :debug and output is redirected' do
      io = StringIO.new
      Ceradoc.configure { |config| config.logging.level = :debug }
      Ceradoc.configure { |config| config.logging.output = io }

      expect { Warning.warn(ceradoc_notice) }.to output(ceradoc_notice).to_stderr
    end
  end

  describe 'an unstamped warning' do
    it 'still reaches stderr' do
      expect { Kernel.warn("plain ruby notice\n") }
        .to output("plain ruby notice\n").to_stderr
    end
  end

  describe 'Kernel.warn' do
    it 'routes a stamped notice through the policy too' do
      expect { Kernel.warn(fallback_notice) }.not_to output.to_stderr
    end
  end
end
