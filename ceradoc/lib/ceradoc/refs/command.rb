# frozen_string_literal: true

require 'thor'

module Ceradoc
  module Refs
    # The `ceradoc refs` command (#762) as a registered Thor::Group, so the
    # CLI class keeps its Metrics/ClassLength budget (the same reason
    # `ceradoc watch` and `ceradoc lsp` are groups). The CLI class also
    # forwards `refs` to {run} so the command stays callable on a CLI
    # instance with +options+ set.
    class Command < Thor::Group
      desc <<~DESC
        Check a set of documents for broken references: an unresolved
        cross-reference or anchor, an unresolvable include, a duplicate anchor,
        or a missing image. Findings are reported grouped by document as text,
        or as the typed Ceradoc::Refs::Report JSON document.

        Includes resolve with the same resolver and base-directory rules as
        `ceradoc convert`; relative image paths resolve against the document
        set root's directory (honouring the imagesdir attribute). With
        --exit-code the command exits 1 when any finding exists and 0 when the
        set is clean, so CI can gate on it.
      DESC

      argument :files, type: :array, default: [],
                       desc: 'Document paths forming the document set'

      class_option :format, desc: 'Output format: text, json', type: :string, default: 'text'
      class_option :exit_code, desc: 'Exit 1 when any finding exists (0 when clean)',
                               type: :boolean, default: false
      class_option :base_dir, desc: 'Base directory for root include resolution (default: dirname of FILE)',
                              type: :string
      class_option :allow_unsafe_includes,
                   desc: 'Disable path-traversal protection for include resolution',
                   type: :boolean, default: false

      def self.banner = 'ceradoc refs FILE... [OPTIONS]'

      # Run the command with +files+ and +options+ (symbol- or string-keyed);
      # shared by the Thor task and the CLI instance forwarder.
      def self.run(files, options = {})
        new(Array(files), normalize_options(options)).invoke_all
      end

      def self.normalize_options(options)
        options.to_h.transform_keys(&:to_s)
      end

      def refs
        if files.empty?
          error 'Error: at least one FILE is required.'
          exit 1
        end

        files.each do |file|
          unless File.exist?(file)
            error "Error: #{file} not found"
            exit 1
          end
        end

        report = Ceradoc::Refs.check(files,
                                     base_dir: options[:base_dir],
                                     allow_unsafe: options[:allow_unsafe_includes])
        write(report)
        exit 1 if options[:exit_code] && !report.empty?
      rescue Ceradoc::Error => e
        error "Error: #{e.message}"
        exit 1
      rescue StandardError => e
        error "Error: #{e.message}"
        exit 1
      end

      private

      def write(report)
        case (options[:format] || 'text').to_s
        when 'text'
          text = report.to_s
          puts text unless text.empty?
        when 'json'
          puts report.to_json(pretty: true)
        else
          error "Error: unknown --format #{options[:format].inspect} (text, json)"
          exit 1
        end
      end

      def error(message) = warn(message)
    end

    # Prepended onto Ceradoc::CLI so `cli.refs(...)` with +options+ set on a
    # CLI instance forwards to {Command}; raw argv-style calls from
    # `Ceradoc::CLI.start` still go through the group's own option parser.
    module CliForwarder
      def refs(*args)
        if args.any? { |arg| arg.to_s.start_with?('-') }
          Command.start(args)
        else
          Command.run(args, options)
        end
      end
    end
  end
end
