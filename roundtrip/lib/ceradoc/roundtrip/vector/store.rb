# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'yaml'

module Ceradoc
  module Roundtrip
    class Vector
      # Disk home of the sealed vector set: the committed fixture data
      # under +roundtrip/vectors/+ and its checksum manifest.
      #
      # Layout, all paths relative to the vectors directory:
      #
      #   manifest.yml                     checksum manifest (generated)
      #   loader_gaps.yml                  generated-loader ratchet (generated)
      #   producer_gaps.yml                generated-serializer ratchet (generated)
      #   expected_downgrades.yml          documented-loss ledger (by hand)
      #   <format>/<layer>/<case>.input    the input text
      #   <format>/<layer>/<case>.json     sealed serialization
      #   <format>/<layer>/<case>.yaml     sealed serialization
      #
      # The directory is sealed data: everything in it is written by
      # the sealer and checksummed by the manifest, except the
      # expected-downgrade ledger, which is written by hand and read by
      # the sealer so each reason is recorded next to the vectors it seals
      # for that case. Hand edits anywhere else are caught by
      # `roundtrip:vectors:verify`.
      class Store
        DIR = File.join(Roundtrip::ROOT, 'vectors')
        MANIFEST = File.join(DIR, 'manifest.yml')
        LOADER_GAPS = File.join(DIR, 'loader_gaps.yml')
        PRODUCER_GAPS = File.join(DIR, 'producer_gaps.yml')
        EXPECTED_DOWNGRADES = File.join(DIR, 'expected_downgrades.yml')

        SCHEMA = 1

        class << self
          # @return [Store] every vector listed by the committed manifest
          def load
            manifest = YAML.safe_load_file(MANIFEST)
            vectors = manifest.fetch('entries').filter_map do |id, entry|
              layer = entry.fetch('layer')
              next unless Capabilities.layer?(layer)

              sealed = entry.fetch('sealed').to_h do |fmt, path|
                [fmt.to_sym, read(path)]
              end
              Vector.new(id, layer, entry.fetch('format').to_sym, read(entry.fetch('input')), sealed)
            end
            new(vectors, manifest)
          end

          # binread survives any wire bytes; the tag is normalized so sealed
          # (multibyte) content compares equal to freshly serialized UTF-8
          def read(path) = File.binread(join(path)).force_encoding('UTF-8')

          def join(path) = File.join(DIR, path)

          # Manifest entry => [(relative path, expected sha256), ...]
          def paths_and_hashes(entry)
            entry.fetch('sha256').map do |kind, hash|
              path = kind == 'input' ? entry.fetch('input') : entry.fetch('sealed').fetch(kind)
              [path, hash]
            end
          end

          # The native reach the sealer writes: +Capabilities::NATIVE_REACH+
          # with string keys, sorted by format, so the sealed statement is
          # stable and every runner reads the same shape.
          def native_reach
            Capabilities::NATIVE_REACH.transform_keys(&:to_s)
                                      .transform_values { |reach| reach.transform_keys(&:to_s) }
                                      .sort.to_h
          end
        end

        attr_reader :vectors

        def initialize(vectors, manifest)
          @vectors = vectors
          @manifest = manifest
        end

        # @return [Hash] the raw committed manifest, for reading the fields
        #   the Vector struct does not carry (e.g. the expected-downgrade
        #   reason recorded next to a vector)
        attr_reader :manifest

        # @return [Hash<String, Hash<String, Boolean>>] the native reach per
        #   (format, layer) as the committed manifest states it
        def native_reach = @manifest.fetch('native_reach')

        # @return [Boolean] whether the committed manifest declares a native
        #   lane for +layer+ and +format+
        def native_lane?(layer, format)
          reach = native_reach.fetch(format.to_s)
          reach.fetch(Capabilities::LAYER_REACH.fetch(layer).to_s, false)
        end

        # @return [Array<String>] "<layer>/<format>" pairs with sealed
        #   vectors and no native lane — reported as not covered, never as
        #   a pass
        def uncovered_lanes
          @vectors.map { |v| [v.layer, v.format] }.uniq
                  .reject { |layer, format| native_lane?(layer, format) }
                  .map { |layer, format| "#{layer}/#{format}" }.sort
        end

        # @return [Array<String>] the reach statement, generated from the
        #   committed manifest (the lines every conformance runner prints)
        def coverage_lines
          Capabilities.coverage_lines(@manifest.fetch('counts'))
        end

        # @return [Array<String>] manifest-listed files whose bytes no
        #   longer match the recorded checksum
        def checksum_mismatches
          @manifest.fetch('entries').flat_map do |_id, entry|
            self.class.paths_and_hashes(entry).filter_map do |path, expected|
              actual = ::Digest::SHA256.file(self.class.join(path)).hexdigest
              "manifest checksum mismatch for #{path}" if actual != expected
            end
          end
        end
      end
    end
  end
end
