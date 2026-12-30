# frozen_string_literal: true

require 'thor'

module Ceradoc
  module Fingerprint
    # The `ceradoc hash` command (#767) as a registered Thor::Group, so the
    # CLI class declares it in one line — its Metrics/ClassLength budget is
    # full, the same reason `ceradoc lsp` (#713) and `ceradoc watch` (#716)
    # are groups.
    #
    # Hashes each FILE to its semantic fingerprint and prints the result:
    # text output is `<fingerprint>  <path>` per file (the checksum-file
    # convention); `--format json` emits the typed {Ceradoc::Fingerprint::Report}.
    class Command < Thor::Group
      desc 'Semantic document fingerprint: format-independent content identity (#767)'

      argument :files, type: :array, default: [], desc: 'Documents to hash'
      class_option :from, aliases: '-f', desc: 'Source format (auto-detected from extension)',
                          type: :string
      class_option :format, desc: 'Output channel: text, json', type: :string, default: 'text'

      def self.banner = 'ceradoc hash FILE... [OPTIONS]'

      def fingerprint
        if files.empty?
          warn 'Error: at least one FILE is required'
          exit 1
        end

        write_report(Report.new(files: files.map { |file| entry_for(file) }))
      rescue Ceradoc::Error => e
        warn "Error: #{e.message}"
        exit 1
      rescue StandardError => e
        warn "Error: #{e.message}"
        exit 1
      end

      private

      # One file's fingerprint entry: the source format (--from, else the
      # extension), the digest and the path as given.
      def entry_for(file)
        unless File.exist?(file)
          warn "Error: #{file} not found"
          exit 1
        end

        source_format = options[:from] ? Ceradoc.normalize_format(options[:from]) : Ceradoc.detect_format(file)
        unless source_format
          warn "Error: Could not determine format for #{file}. Use --from option."
          exit 1
        end

        Entry.new(
          path: file,
          fingerprint: Ceradoc.fingerprint(file, from: source_format),
          format: source_format.to_s
        )
      end

      # Emit the report on the requested output channel: one
      # `<fingerprint>  <path>` line per file, or the generated JSON document.
      def write_report(report)
        case (options[:format] || 'text').to_s
        when 'text'
          text = report.to_s
          puts text unless text.empty?
        when 'json'
          puts report.to_json(pretty: true)
        else
          warn "Error: unknown --format #{options[:format].inspect} (text, json)"
          exit 1
        end
      end
    end
  end
end
