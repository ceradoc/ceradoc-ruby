# frozen_string_literal: true

require 'digest'

module Ceradoc
  # External-reference lifecycle over CoreModel documents (#2173).
  #
  # An external reference is a file or URI a document points at: an
  # include, embed, image, snippet, local link, or a data file named by a
  # block attribute (`data=`, `config_yaml=`). Every reference is a typed
  # {Reference} node with its source span, resolved path/URI, media type
  # and lifecycle state:
  #
  #   unchecked -> checked -> validated
  #
  # The lifecycle is deliberately split:
  #
  #   Ceradoc.check_refs(sources)                # stat/readability only
  #   Ceradoc.validate_refs(sources)             # runs registered validators
  #   Ceradoc.realize_all(report)                # opt-in content realization
  #
  # Checking never reads file contents. Validators receive the {Reference}
  # and realize content on demand; builds that need every payload in memory
  # call {realize_all} explicitly and pay that documented cost. Validator
  # exceptions are caught and reported as structured diagnostics instead of
  # escaping as unhandled errors (for example a malformed SVG raising in a
  # parser).
  module ExternalReferences
    autoload :Checker, "#{__dir__}/external_references/checker"
    autoload :Collector, "#{__dir__}/external_references/collector"
    autoload :Diagnostic, "#{__dir__}/external_references/diagnostic"
    autoload :Reference, "#{__dir__}/external_references/reference"
    autoload :Report, "#{__dir__}/external_references/report"
    autoload :ValidatorError, "#{__dir__}/external_references/validator_error"
    autoload :ValidatorRegistry, "#{__dir__}/external_references/validator_registry"
    autoload :Validators, "#{__dir__}/external_references/validators"
    autoload :ValidationCache, "#{__dir__}/external_references/validation_cache"

    # Media types by lower-case extension (with no leading dot). Unknown
    # extensions fall back to application/octet-stream when resolved.
    EXTENSION_MEDIA_TYPES = {
      'adoc' => 'text/asciidoc',
      'asciidoc' => 'text/asciidoc',
      'csv' => 'text/csv',
      'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'gif' => 'image/gif',
      'html' => 'text/html',
      'jpeg' => 'image/jpeg',
      'jpg' => 'image/jpeg',
      'json' => 'application/json',
      'lml' => 'application/lml',
      'md' => 'text/markdown',
      'odt' => 'application/vnd.oasis.opendocument.text',
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'svg' => 'image/svg+xml',
      'txt' => 'text/plain',
      'webp' => 'image/webp',
      'xml' => 'application/xml',
      'yaml' => 'application/yaml',
      'yml' => 'application/yaml'
    }.freeze

    class << self
      # Cheap external-reference check: resolves every reference and records
      # whether it exists and is readable. Never reads file content.
      #
      # @param sources [String, Array<String>, SourceGraph::Graph, CoreModel::Base]
      # @param source [String, nil] source path for a CoreModel input
      # @param base_dir [String, nil] include/base directory
      # @param allow_unsafe [Boolean] allow includes outside base_dir
      # @param resolver [Object, Symbol, nil] include resolver
      # @param context [Ceradoc::Context]
      # @return [Report]
      def check(sources, source: nil, base_dir: nil, allow_unsafe: false,
                resolver: nil, context: Ceradoc.context)
        Checker.new(context: context, base_dir: base_dir,
                    allow_unsafe: allow_unsafe, resolver: resolver)
               .check(sources, source: source)
      end

      # Build an external-asset manifest for a document set / collection.
      # Runs the full check + validate lifecycle over every source and its
      # include closure, then records a content checksum (SHA-256) and size
      # for each readable local asset without retaining its bytes. The
      # returned Report is the manifest: each Reference carries resolved
      # path, media type, checksum, check/validate state and diagnostics;
      # missing or invalid assets are reported before compile.
      #
      # @param sources [String, Array<String>, SourceGraph::Graph, CoreModel::Base]
      # @return [Report]
      def manifest(sources, source: nil, base_dir: nil, allow_unsafe: false,
                   resolver: nil, validators: nil, cache: nil,
                   context: Ceradoc.context)
        report = validate(sources, source: source, base_dir: base_dir,
                                   allow_unsafe: allow_unsafe, resolver: resolver,
                                   validators: validators, cache: cache, context: context)
        report.references.each { |reference| populate_checksum(reference) }
        report
      end

      # Check and validate references with the registered validators (or an
      # explicit registry). A validator is called as +validator.call(reference)+
      # and returns nil, a {Diagnostic}, or an array of {Diagnostic}s.
      #
      # @param sources [String, Array<String>, SourceGraph::Graph, CoreModel::Base]
      # @param validators [ValidatorRegistry, nil] default registry when nil
      # @return [Report]
      def validate(sources, source: nil, base_dir: nil, allow_unsafe: false,
                   resolver: nil, validators: nil, cache: nil,
                   context: Ceradoc.context)
        Checker.new(context: context, base_dir: base_dir,
                    allow_unsafe: allow_unsafe, resolver: resolver,
                    validators: validators || self.validators,
                    cache: cache)
               .validate(sources, source: source)
      end

      # Record size and SHA-256 checksum on a checked local reference
      # without realizing its content into memory.
      def populate_checksum(reference)
        return reference unless reference.is_a?(Reference)
        return reference if reference.external? || !reference.checked?

        path = reference.resolved_path
        return reference unless path && File.file?(path)

        reference.size ||= File.size(path)
        reference.checksum ||= Digest::SHA256.file(path).hexdigest
        reference
      rescue SystemCallError
        reference
      end

      # Register a validator on the default registry, keyed by media type or
      # extension (e.g. +'image/svg+xml'+, +'svg'+, +'.svg'+).
      def register_validator(key, validator = nil, name: nil, &)
        validators.register(key, validator, name: name, &)
      end

      # The default validator registry for the current Ractor.
      def validators
        RactorSupport.fetch(:ceradoc_external_ref_validators) do
          ValidatorRegistry.default_registry
        end
      end

      # Reset the default validator registry (tests / process bootstrap).
      def reset_validators!
        RactorSupport.store(:ceradoc_external_ref_validators,
                            ValidatorRegistry.default_registry)
      end

      # The metadata-only validation cache for the current Ractor.
      def cache
        RactorSupport.fetch(:ceradoc_external_ref_cache) do
          ValidationCache.new
        end
      end

      # Clear the current Ractor's validation cache.
      def clear_cache!
        RactorSupport.store(:ceradoc_external_ref_cache, ValidationCache.new)
      end

      # Realize one reference's content into memory (opt-in). Returns the raw
      # bytes/string and records size, checksum and content on the reference.
      def realize(reference)
        Checker.realize(reference)
      end

      # Build an unchecked external-reference node from a Reference::Edge
      # (for example the image_ref edge maintained on CoreModel::Image).
      def reference_from_edge(edge, source: nil, line: nil, column: nil,
                              base_dir: nil, imagesdir: nil)
        address = edge.address
        return nil unless address.is_a?(Ceradoc::Reference::Address)

        target = address.target.to_s
        return nil if target.empty?

        kind = edge_kind(edge.kind)
        if address.scheme == 'url'
          return Reference.new(
            kind: kind, target: target, source: source, line: line,
            column: column, element_id: edge.source_id,
            element_path: edge.source_id, uri: target,
            media_type: media_type_for(target), external: true,
            state: Reference::STATE_UNCHECKED, checked: false
          )
        end

        resolved = resolve_edge_path(kind, target, imagesdir, base_dir)
        Reference.new(
          kind: kind, target: target, source: source, line: line,
          column: column, element_id: edge.source_id,
          element_path: edge.source_id, resolved_path: resolved,
          uri: resolved ? "file://#{resolved}" : nil,
          media_type: media_type_for(resolved || target),
          state: Reference::STATE_UNCHECKED, checked: false
        )
      end

      # Check and validate a single Reference::Edge, returning a checked
      # (and validated when a validator matches) Reference node.
      def check_edge(edge, source: nil, line: nil, column: nil, base_dir: nil,
                     imagesdir: nil, validators: nil, cache: nil,
                     context: Ceradoc.context)
        reference = reference_from_edge(
          edge,
          source: source, line: line, column: column,
          base_dir: base_dir, imagesdir: imagesdir
        )
        return nil unless reference

        Checker.new(
          context: context, base_dir: base_dir, validators: validators,
          cache: cache
        ).check_single(reference)
      end

      # Realize every non-remote, checked reference in a report, populating
      # content, size, checksum and realized=true. Returns the report.
      def realize_all(report)
        report.realize_all
      end
      alias internalize_all realize_all

      # Media type for a path, URI or extension string.
      def media_type_for(target)
        path = target.to_s.split(/[?#]/, 2).first.to_s
        ext = File.extname(path).delete_prefix('.').downcase
        EXTENSION_MEDIA_TYPES[ext] || 'application/octet-stream'
      end

      private

      def edge_kind(raw)
        name = raw.to_s
        name.end_with?('_ref') ? name.delete_suffix('_ref') : name
      end

      def resolve_edge_path(kind, target, imagesdir, base_dir)
        base = base_dir ? File.expand_path(base_dir) : Dir.pwd
        if kind == 'image' && imagesdir && !imagesdir.to_s.empty?
          File.expand_path(File.join(imagesdir.to_s, target), base)
        else
          File.expand_path(target, base)
        end
      end
    end
  end
end
