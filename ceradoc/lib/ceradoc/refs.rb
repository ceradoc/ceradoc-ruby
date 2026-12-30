# frozen_string_literal: true

module Ceradoc
  # Cross-reference, anchor, include and image integrity report over a
  # document set (#762).
  #
  # Ceradoc owns the parsed model of every document, so it can answer
  # whether a set of documents is internally coherent without an
  # Asciidoctor install:
  #
  #   unresolved_xref      a `<<anchor>>` / `xref:target[]` whose anchor
  #                        (or cross-document target) does not exist
  #   unresolved_include   an `include::path[]` the IncludeResolver
  #                        cannot resolve
  #   duplicate_anchor     an anchor (`[[id]]` / `[#id]`) defined more
  #                        than once in an assembled document
  #   missing_image        an `image::path[]` / `image:path[]` whose file
  #                        does not exist
  #
  #   report = Ceradoc::Refs.check(["manual.adoc", "glossary.adoc"])
  #   report.empty?            # => false
  #   report.findings.each { |finding| puts finding }
  #   report.to_json           # generated lutaml mapping
  #
  # Anchors are collected from every document in the set and from the
  # files included by them; cross-document references resolve through
  # the source graph. Include resolution uses the same
  # {Ceradoc::IncludeResolver} rules the CLI uses: a root document's
  # includes resolve against its own directory (or +base_dir+), and a
  # nested include re-roots against the including file's directory.
  # Relative image paths resolve against the assembled document's root
  # directory (honouring the `imagesdir` attribute), as AsciiDoc does.
  module Refs
    autoload :Checker, "#{__dir__}/refs/checker"
    autoload :CliForwarder, "#{__dir__}/refs/command"
    autoload :Collector, "#{__dir__}/refs/collector"
    autoload :Command, "#{__dir__}/refs/command"
    autoload :Finding, "#{__dir__}/refs/finding"
    autoload :Report, "#{__dir__}/refs/report"

    class << self
      # Check a document set for reference, anchor, include and image
      # integrity.
      #
      # @param sources [String, Array<String>, SourceGraph::Graph] the
      #   document paths (or an existing SourceGraph whose nodes are the
      #   set)
      # @param allow_unsafe [Boolean] disable include path-traversal
      #   protection, matching `ceradoc convert --allow-unsafe-includes`
      # @param base_dir [String, nil] base directory for the root
      #   documents' includes (default: each document's own directory)
      # @param resolver [Object, Symbol, nil] include resolver; defaults
      #   to the filesystem resolver
      # @param context [Ceradoc::Context]
      # @return [Ceradoc::Refs::Report]
      def check(sources, allow_unsafe: false, base_dir: nil, resolver: nil,
                context: Ceradoc.context)
        Checker.new(context: context, allow_unsafe: allow_unsafe,
                    base_dir: base_dir, resolver: resolver).check(sources)
      end
    end
  end
end
