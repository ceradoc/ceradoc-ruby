# frozen_string_literal: true

require 'tmpdir'

module Ceradoc
  module Lint
    # Runs rules over the format model trees a SourceGraph exposes.
    # Files parse lazily — only when a rule set exists for their
    # format — so linting a mixed corpus costs nothing for formats
    # without rules.
    class Runner
      def initialize(format: nil, only: nil, except: nil,
                     registry: Ceradoc.context.lint, context: Ceradoc.context)
        @format = format
        @only = only
        @except = except
        @registry = registry
        @context = context
      end

      attr_reader :registry

      # @param sources [String, Array<String>, SourceGraph::Graph]
      # @return [Array<Diagnostic>]
      def run(sources)
        graph = build_graph(sources)
        graph.nodes.flat_map { |node| lint_node(node) }
             .sort_by { |v| [v.anchor, v.code] }
      end

      # Lint text that is not a file on disk (#710): the same rule set
      # and rule selection as {#run}, over +text+ parsed in +format+,
      # every finding anchored at +anchor+ — what the language server
      # needs for a document that lives only in an editor buffer.
      #
      # @param text [String] the source text
      # @param format [Symbol] the source format
      # @param anchor [String] the diagnostic anchor (a document URI)
      # @return [Array<Diagnostic>]
      def run_text(text, format:, anchor:)
        rules = rules_for(format)
        return [] if rules.empty?

        format_module = @context.get_format(format)
        if format_module.nil?
          raise Ceradoc::UnsupportedFormatError.new(
            format, available: @context.registered_formats
          )
        end

        check(rules, format_module.parse(text), anchor)
      end

      # The mechanical fixes the format's rule set offers for in-memory
      # text (#764). Rules opt in by overriding {Rule#fixes}; text that
      # does not parse offers no fixes rather than raising.
      #
      # @param text [String] the source text
      # @param format [Symbol] the source format
      # @param anchor [String] the diagnostic anchor
      # @return [Array<Ceradoc::Lint::Fix>]
      def fixes_text(text, format:, anchor:)
        rules = rules_for(format)
        return [] if rules.empty?

        format_module = @context.get_format(format)
        return [] if format_module.nil?

        tree = format_module.parse(text)
        rules.flat_map { |rule| rule.new.fixes(tree, anchor) }
      rescue StandardError
        []
      end

      private

      def build_graph(sources)
        return sources if sources.is_a?(SourceGraph::Graph)

        SourceGraph.build(Array(sources), sidecar: null_sidecar, context: @context)
      end

      # Lint runs should never silently create cache entries in the
      # user's XDG dir unless persist is explicit.
      def null_sidecar
        SourceGraph::Sidecar.new(File.join(Dir.tmpdir, "ceradoc-lint-#{Process.pid}"))
      end

      def lint_node(node)
        format = @format || node.format
        rules = rules_for(format)
        return [] if rules.empty?

        check(rules, node.parsed, node.path)
      rescue Ceradoc::UnsupportedFormatError
        []
      end

      # The rule set run over +tree+ with +anchor+ on every finding.
      # A registry entry may be a rule class (instantiated per run) or a
      # configured rule instance (a rule bound to a vocabulary or schema).
      def check(rules, tree, anchor)
        rules.flat_map do |rule|
          instance = rule.is_a?(Class) ? rule.new : rule
          instance.check(tree, anchor)
        end
      end

      def rules_for(format)
        @registry.for_format(format, only: @only, except: @except)
      end
    end
  end
end
