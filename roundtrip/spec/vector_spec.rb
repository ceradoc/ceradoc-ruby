# frozen_string_literal: true

require_relative 'spec_helper'

# The sealed parity vectors, run against the Ruby lane
# (docs/_references/parity-vectors.adoc). Byte equality is the hard,
# un-ratcheted property; structural equality and the producer gaps are
# bistable ratchets, the KnownFailures pattern applied to machinery.
#
# Run one source format only with
#   ROUNDTRIP_FORMAT=markdown bundle exec rspec roundtrip/spec/vector_spec.rb
RSpec.describe 'Parity vectors' do
  include_context 'skip under cross-format pollution'

  vectors = Ceradoc::Roundtrip::Vector::Store.load
  loader_gaps = Ceradoc::Roundtrip::Vector::Gaps.load(Ceradoc::Roundtrip::Vector::Store::LOADER_GAPS)
  producer_gaps = Ceradoc::Roundtrip::Vector::Gaps.load(Ceradoc::Roundtrip::Vector::Store::PRODUCER_GAPS)
  downgrades = Ceradoc::Roundtrip::Vector::ExpectedDowngrades.load

  wanted = ENV['ROUNDTRIP_FORMAT']&.to_sym
  selected = vectors.vectors.select { |v| wanted.nil? || v.format == wanted }
  results = {}

  gap_id = ->(vector, fmt) { "#{vector.case_id}@#{vector.layer}:#{fmt}" }
  in_wanted_format = ->(id) { wanted.nil? || id.start_with?("#{wanted}:") }

  describe 'manifest integrity' do
    it 'matches the checksum of every listed file' do
      expect(vectors.checksum_mismatches).to eq([])
    end

    it 'seals at least one vector for every layer and format' do
      sealed = selected.map { |v| [v.layer, v.format] }.uniq
      expected = Ceradoc::Roundtrip::Vector::Capabilities::LAYERS.flat_map do |layer, formats|
        formats.keys.select { |format| wanted.nil? || format == wanted }.map { |format| [layer, format] }
      end
      expect(sealed).to include(*expected)
    end

    # The parity statement, part of the sealed data: reach is recorded per
    # (format, layer), so a format whose parse lane is native but whose hub
    # lane is not (RST today) states exactly that. A layer declared native
    # here without a lane in the pinned engine would turn every Ruby-only
    # vector into a false cross-runtime claim.
    it 'records native reach per (format, layer), generated from the capabilities' do
      capabilities = Ceradoc::Roundtrip::Vector::Capabilities
      expect(vectors.native_reach).to eq(Ceradoc::Roundtrip::Vector::Store.native_reach)

      # every format that seals a vector states its layers (parse and hub
      # always, mirror only for the formats that seal Mirror vectors), plus
      # the serializer-only formats (OSCAL: no parse lane, no corpus vectors)
      sealed_formats = vectors.vectors.map { |v| v.format.to_s }.uniq
      serializer_only = capabilities::SERIALIZER_ONLY_FORMATS.map(&:to_s)
      expect(vectors.native_reach.keys).to match_array(sealed_formats + serializer_only)
      vectors.native_reach.each do |format, reach|
        expected = %w[parse hub]
        expected << 'mirror' if capabilities::LAYERS.fetch('mirror').key?(format.to_sym)
        expect(reach.keys).to match_array(expected)
        expect(reach.values).to all(be(true).or(be(false)))
      end
    end

    it 'records serializer-only formats without a parse lane or corpus vectors' do
      capabilities = Ceradoc::Roundtrip::Vector::Capabilities
      capabilities::SERIALIZER_ONLY_FORMATS.each do |format|
        key = format.to_s
        expect(vectors.native_reach.fetch(key)).to eq('parse' => false, 'hub' => true)
        expect(vectors.vectors.select { |v| v.format == format }).to eq([])
      end
    end

    it 'keeps native_lane_formats as the derived formats whose every layer is native' do
      capabilities = Ceradoc::Roundtrip::Vector::Capabilities
      derived = vectors.native_reach.select { |_format, reach| reach.values.all? }.keys.sort
      expect(vectors.manifest.fetch('native_lane_formats')).to eq(derived)
      expect(derived).to match_array(capabilities.native_lane_formats.map(&:to_s))
    end

    it 'states a reach line for every (format, layer) that seals a vector' do
      sealed = selected.map { |v| "#{v.format}/#{v.layer}" }.uniq
      lines = vectors.coverage_lines
      expect(lines.map { |line| line[0, line.index(':')] }).to include(*sealed)

      pattern = %r{\A[\w-]+/[\w-]+: (covered \(native lane; \d+ vectors\)|not covered \(no native lane; \d+ vectors\))\z}
      expect(lines).to all(match(pattern))
    end

    it 'names the lanes with sealed vectors and no native lane as not covered' do
      sealed = selected.map { |v| [v.layer, v.format] }.uniq
      expected = sealed.reject { |layer, format| vectors.native_lane?(layer, format) }
                       .map { |layer, format| "#{layer}/#{format}" }.sort
      uncovered = vectors.uncovered_lanes.select { |lane| wanted.nil? || lane.end_with?("/#{wanted}") }

      # a not-covered lane is reported as such, never counted as a native pass
      expect(uncovered).to eq(expected)
      uncovered.each do |lane|
        layer, format = lane.split('/', 2)
        prefix = "#{format}/#{layer}: not covered (no native lane; "
        expect(vectors.coverage_lines.grep(/\A#{Regexp.escape(prefix)}\d+ vectors\)\z/)).not_to be_empty
      end
    end
  end

  # The expected-downgrade ledger (roundtrip/vectors/expected_downgrades.yml)
  # is hand-maintained, so the spec is what keeps it truthful: every entry
  # names a corpus case, seals a vector, is recorded next to that vector in
  # the manifest, and — when the round-trip harness still fails the case —
  # is also a known failure, because the harness pends it there.
  describe 'expected downgrades' do
    it 'names only cases that exist in the corpus' do
      ids = Ceradoc::Roundtrip::Corpus.cases.map(&:id)

      expect(downgrades.ids - ids).to eq([])
    end

    it 'seals a vector for every entry' do
      sealed = vectors.vectors.map(&:case_id)

      expect(downgrades.ids - sealed).to eq([])
    end

    it 'records the reason next to exactly the vectors an entry names' do
      recorded = vectors.manifest.fetch('entries').filter_map do |id, entry|
        [id, entry['expected_downgrade']] if entry.key?('expected_downgrade')
      end.to_h

      expect(recorded).to eq(vectors.vectors.filter_map do |vector|
        reason = downgrades.reason(vector.case_id)
        [vector.id, reason] if reason
      end.to_h)
    end

    it 'is a known failure too wherever the harness still fails the case' do
      known = Ceradoc::Roundtrip::KnownFailures.new
      failing = downgrades.select(Ceradoc::Roundtrip::Corpus.cases).filter_map do |kase|
        # The round-trip harness only checks the text formats in FORMATS.
        next unless Ceradoc::Roundtrip::FORMATS.include?(kase.format)

        kase.id if Ceradoc::Roundtrip::Checker.new.call(kase)
      end

      expect(failing - known.ids).to eq([])
    end
  end

  describe 'byte equality (deterministic serializer)' do
    selected.each do |vector|
      vector.sealed.sort.each do |fmt, _bytes|
        it "#{vector.id} [#{fmt}]" do
          outcome = results[vector.id] ||= Ceradoc::Roundtrip::VectorHarness.call(vector)
          result = outcome.find { |r| r.property == :byte_equality && r.format == fmt }

          expect(result&.detail).to be_nil, result.to_s
        end
      end
    end
  end

  describe 'structural equality (generated loader)' do
    selected.each do |vector|
      vector.sealed.sort.each do |fmt, _bytes|
        id = gap_id.call(vector, fmt)

        it "#{vector.id} [#{fmt}]" do
          pending(loader_gaps.reason(id)) if loader_gaps.include?(id)

          outcome = results[vector.id] ||= Ceradoc::Roundtrip::VectorHarness.call(vector)
          result = outcome.find { |r| r.property == :structural_equality && r.format == fmt }

          expect(result&.detail).to be_nil, result.to_s
        end
      end
    end
  end

  describe 'producer gaps ratchet' do
    # Which (vector, serialization format) generations fail right now.
    # One aggregated example: the sweep duplicates the byte loop's
    # parses and is not worth one example per gap. A parse crash is the
    # round-trip harness's business, not a serialization gap.
    it 'lists exactly the serializations that cannot generate' do
      failing = {}
      Ceradoc::Roundtrip::VectorSealer.curated_cases.each do |kase|
        next unless in_wanted_format.call(kase.id)

        Ceradoc::Roundtrip::Vector::Capabilities.layers_for(kase.format, kase.id).each do |layer|
          lane = Ceradoc::Roundtrip::Vector::Capabilities.ruby_lane(layer, kase.format)
          Ceradoc::Roundtrip::Vector::Capabilities::SEALED_FORMATS.each do |fmt|
            # the sealer seals only DETERMINISTIC generations (two fresh
            # parses serialize identically) — the sweep must apply the
            # same criterion or the ledger drifts from the truth
            first = lane.parse.call(kase.text)
            second = lane.parse.call(kase.text)
            lane.serializers.fetch(fmt).call(first)
            second_bytes = lane.serializers.fetch(fmt).call(second)
            raise ArgumentError, 'nondeterministic serialization' if lane.serializers.fetch(fmt).call(first) != second_bytes
          rescue StandardError => e
            failing["#{kase.id}@#{layer}:#{fmt}"] = "#{e.class}: #{e.message.lines.first&.chomp}"
          end
        end
      rescue StandardError
        nil
      end

      listed = producer_gaps.ids.select { |id| in_wanted_format.call(id) }
      drift = (listed - failing.keys) + (failing.keys - listed)
      expect(drift).to eq([]), <<~TEXT
        producer gap list out of date (re-run rake roundtrip:vectors:seal):
          listed but generating now: #{(listed - failing.keys).sort.join(', ')}
          failing now but unlisted: #{(failing.keys - listed).sort.join(', ')}
      TEXT
    end

    it 'uses vector-shaped ids' do
      layers = Ceradoc::Roundtrip::Vector::Capabilities::LAYERS.keys.join('|')
      formats = Ceradoc::Roundtrip::Vector::Capabilities::SEALED_FORMATS.join('|')

      expect(producer_gaps.ids).to all(match(/@(#{layers}):(#{formats})\z/))
    end
  end

  it 'loader gaps and producer gaps are disjoint (a generation that raises cannot also load)' do
    expect(loader_gaps.ids & producer_gaps.ids).to eq([])
  end
end
