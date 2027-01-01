# frozen_string_literal: true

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

      # Check and validate references with the registered validators (or an
      # explicit registry). A validator is called as +validator.call(reference)+
      # and returns nil, a {Diagnostic}, or an array of {Diagnostic}s.
      #
      # @param sources [String, Array<String>, SourceGraph::Graph, CoreModel::Base]
      # @param validators [ValidatorRegistry, nil] default registry when nil
      # @return [Report]
      def validate(sources, source: nil, base_dir: nil, allow_unsafe: false,
                   resolver: nil, validators: nil, context: Ceradoc.context)
        Checker.new(context: context, base_dir: base_dir,
                    allow_unsafe: allow_unsafe, resolver: resolver,
                    validators: validators || self.validators)
               .validate(sources, source: source)
      end

      # Register a validator on the default registry, keyed by media type or
      # extension (e.g. +'image/svg+xml'+, +'svg'+, +'.svg'+).
      def register_validator(key, validator = nil, name: nil, &block)
        validators.register(key, validator, name: name, &block)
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

      # Realize one reference's content into memory (opt-in). Returns the raw
      # bytes/string and records size, checksum and content on the reference.
      def realize(reference)
        Checker.realize(reference)
      end

      # Realize every non-remote, checked reference in a report, populating
      # content, size, checksum and realized=true. Returns the report.
      def realize_all(report)
        report.realize_all
      end
      alias internalize_all realize_all

      # Media type for a path, URI or extension string.
      def media_type_for(target)
        ext = File.extname(target.to_s.split(/[?#]/, 2).first.to_s)
                   .delete_prefix('.').downcase
        EXTENSION_MEDIA_TYPES[ext] || 'application/octet-stream'
      end
    end
  end
end
