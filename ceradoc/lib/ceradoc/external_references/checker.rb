# frozen_string_literal: true

require 'base64'
require 'digest'

module Ceradoc
  module ExternalReferences
    # Runs the external-reference lifecycle: collect -> check (stat and
    # readability) -> validate (pluggable validators, content realized only
    # on demand) -> optional realize_all/internalize_all.
    class Checker
      def self.realize(reference)
        return nil unless reference.is_a?(Reference)
        return reference.decoded_content if reference.realized?
        return nil if reference.external?

        path = reference.resolved_path
        return nil unless path && File.file?(path) && File.readable?(path)

        bytes = File.binread(path)
        reference.size = bytes.bytesize
        reference.checksum = Digest::SHA256.hexdigest(bytes)
        if text_content?(bytes)
          reference.content = bytes.dup.force_encoding(Encoding::UTF_8)
          reference.content_encoding = 'utf-8'
        else
          reference.content = Base64.strict_encode64(bytes)
          reference.content_encoding = 'base64'
        end
        reference.realized = true
        reference.decoded_content
      end

      def self.text_content?(bytes)
        return false if bytes.include?("\x00".b)

        bytes.dup.force_encoding(Encoding::UTF_8).valid_encoding?
      end
      private_class_method :text_content?

      def initialize(context: Ceradoc.context, base_dir: nil,
                     allow_unsafe: false, resolver: nil, validators: nil,
                     cache: nil)
        @context = context
        @base_dir = base_dir
        @allow_unsafe = allow_unsafe
        @resolver = resolver
        @validators = validators || ExternalReferences.validators
        @cache = cache == false ? nil : (cache || ExternalReferences.cache)
      end

      # Cheap check: resolve and stat every reference without reading
      # content.
      def check(sources, source: nil)
        references = collect(sources, source: source)
        references.each { |reference| check_reference(reference) }
        build_report(references)
      end

      # Check and then run every matching validator on checked references.
      def validate(sources, source: nil)
        references = collect(sources, source: source)
        references.each do |reference|
          check_reference(reference)
          validate_reference(reference)
        end
        build_report(references)
      end

      # Check and validate one prepared Reference node (edge helper).
      def check_single(reference, validate: true)
        check_reference(reference)
        validate_reference(reference) if validate
        reference
      end

      private

      def collect(sources, source: nil)
        collector = Collector.new(
          context: @context, base_dir: @base_dir,
          allow_unsafe: @allow_unsafe, resolver: @resolver
        )
        collector.collect(sources, source: source, base_dir: @base_dir)
        collector.references
      end

      def check_reference(reference)
        return if reference.external?

        if reference.resolution_error
          reference.checked = false
          reference.state = Reference::STATE_UNCHECKED
          add_diagnostic(
            reference,
            Diagnostic.new(
              code: 'ref_unsafe',
              severity: Diagnostic::SEVERITY_ERROR,
              message: reference.resolution_error,
              source: reference.source, line: reference.line,
              column: reference.column, target: reference.target,
              element_id: reference.element_id,
              element_path: reference.element_path
            )
          )
          return
        end

        path = reference.resolved_path
        if path.nil? || !File.exist?(path)
          missing!(reference, "external reference not found: #{reference.target}")
        elsif !File.file?(path)
          missing!(reference, "external reference is not a file: #{reference.target}")
        elsif !File.readable?(path)
          reference.checked = false
          reference.state = Reference::STATE_MISSING
          add_diagnostic(
            reference,
            Diagnostic.new(
              code: 'ref_unreadable',
              severity: Diagnostic::SEVERITY_ERROR,
              message: "external reference is not readable: #{reference.target}",
              source: reference.source, line: reference.line,
              column: reference.column, target: reference.target,
              element_id: reference.element_id,
              element_path: reference.element_path
            )
          )
        else
          reference.checked = true
          reference.validated = false
          reference.state = Reference::STATE_CHECKED
          reference.size = File.size(path)
          reference.media_type = ExternalReferences.media_type_for(path)
        end
      end

      def missing!(reference, message)
        reference.checked = false
        reference.state = Reference::STATE_MISSING
        add_diagnostic(
          reference,
          Diagnostic.new(
            code: 'ref_missing',
            severity: Diagnostic::SEVERITY_ERROR,
            message: message,
            source: reference.source, line: reference.line,
            column: reference.column, target: reference.target,
            element_id: reference.element_id,
            element_path: reference.element_path
          )
        )
      end

      def validate_reference(reference)
        return unless reference.checked?

        matched = @validators.for(reference)
        return if matched.empty?

        was_realized = reference.realized?
        reference.validated = true
        ok = true
        matched.each do |entry|
          cached_or_run_validator(entry, reference).each do |diagnostic|
            diagnostic = complete_diagnostic(diagnostic, reference, entry.name)
            add_diagnostic(reference, diagnostic)
            ok = false if diagnostic.error?
          end
        end
        reference.state = ok ? Reference::STATE_VALIDATED : Reference::STATE_INVALID
        clear_transient_content(reference, was_realized)
      end

      def cached_or_run_validator(entry, reference)
        key = @cache && cache_key(reference, entry)
        if key
          cached = @cache.fetch(key)
          return cached.map { |diagnostic| diagnostic_copy(diagnostic) } if cached
        end
        diagnostics = run_validator(entry, reference)
        @cache.store(key, diagnostics.map { |d| diagnostic_copy(d) }) if key
        diagnostics
      end

      def cache_key(reference, entry)
        path = reference.resolved_path
        return nil unless path && File.file?(path)

        stat = File.stat(path)
        [path, stat.size, stat.mtime.to_i, stat.mtime.nsec,
         entry.key, entry.name, entry.validator.object_id]
      rescue SystemCallError
        nil
      end

      def diagnostic_copy(diagnostic)
        return diagnostic unless diagnostic.is_a?(Diagnostic)

        Diagnostic.new(
          code: diagnostic.code, severity: diagnostic.severity,
          message: diagnostic.message, source: diagnostic.source,
          line: diagnostic.line, column: diagnostic.column,
          validator: diagnostic.validator, repair: diagnostic.repair
        )
      end

      def clear_transient_content(reference, was_realized)
        return if was_realized || !reference.realized?

        reference.content = nil
        reference.content_encoding = nil
        reference.realized = false
      end

      def run_validator(entry, reference)
        result = entry.validator.call(reference)
        normalize_result(result)
      rescue StandardError => e
        [failure_diagnostic(e, entry, reference)]
      end

      def failure_diagnostic(error, entry, reference)
        validator_error = error.is_a?(ValidatorError) ? error : nil
        Diagnostic.new(
          code: validator_error&.code || 'ref_validator_error',
          severity: Diagnostic::SEVERITY_ERROR,
          message: "validator #{entry.name} failed for #{reference.target}: " \
                   "#{error.class}: #{error.message}",
          source: validator_error&.source || reference.source,
          line: validator_error&.line || reference.line,
          column: validator_error&.column || reference.column,
          target: reference.target,
          element_id: reference.element_id,
          element_path: reference.element_path,
          validator: entry.name,
          repair: validator_error&.repair
        )
      end

      def normalize_result(result)
        case result
        when nil then []
        when Diagnostic then [result]
        when Array then result.flatten.compact
        else
          raise ArgumentError,
                "validator returned #{result.class}; expected Diagnostic or Array"
        end
      end

      def complete_diagnostic(diagnostic, reference, validator_name)
        return diagnostic unless diagnostic.is_a?(Diagnostic)

        diagnostic.source = reference.source if diagnostic.source.nil?
        diagnostic.line = reference.line if diagnostic.line.nil?
        diagnostic.column = reference.column if diagnostic.column.nil?
        diagnostic.target = reference.target if diagnostic.target.nil?
        diagnostic.element_id = reference.element_id if diagnostic.element_id.nil?
        diagnostic.element_path = reference.element_path if diagnostic.element_path.nil?
        diagnostic.validator = validator_name if diagnostic.validator.nil?
        diagnostic
      end

      def add_diagnostic(reference, diagnostic)
        reference.add_diagnostic(diagnostic)
      end

      def build_report(references)
        diagnostics = references.flat_map { |reference| Array(reference.diagnostics) }
        Report.new(references: references, diagnostics: diagnostics)
      end
    end
  end
end
