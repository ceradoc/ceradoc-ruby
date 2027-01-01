# frozen_string_literal: true

module Ceradoc
  # Ractor support for the context-enclosure architecture.
  #
  # Everything mutable Ceradoc needs lives in a {Context} (formats,
  # hooks, configuration, lint rules, validation schema) — a Context
  # built inside any Ractor is complete on its own, so no operating
  # state crosses a Ractor boundary. Two Ruby-level details remain:
  #
  # * Global READ-ONLY content (frozen tables, model classes, sealed
  #   grammar artifacts) is shared by every Ractor.
  # * Derived caches that are expensive to rebuild but carry no
  #   user-visible state (a loaded extension handle, a parsed grammar
  #   artifact, native engine handles) live in per-Ractor storage:
  #   +Ractor.current[]+ is isolated per Ractor but shared across all
  #   fibers in that Ractor, so every Ractor gets its own copy while
  #   fibers within a Ractor share the cache.
  # * A method defined with +define_method+ is callable from other
  #   Ractors only when its defining Proc is shareable; use
  #   {define_shareable_method} for such definitions.
  module RactorSupport
    STORE_KEY = :ceradoc_ractor_local
    UNDEFINED = Object.new.freeze
    private_constant :UNDEFINED

    # Constants a worker Ractor needs loaded on the main Ractor first:
    # Ruby 3.3 refuses autoload from a non-main Ractor, and the sealed
    # registries in {preload_worker_dependencies} must be built before a
    # worker inherits them.
    PRELOAD_CONSTANTS = %w[
      Ceradoc::AsciiDoc::Model
      Ceradoc::AsciiDoc::Serializer
      Ceradoc::AsciiDoc::Transform::ElementTransformers::AdmonitionStyles
      Ceradoc::Mirror::Node
      Ceradoc::Mirror::Mark
      Ceradoc::Mirror::ParseError
      Ceradoc::Mirror::Parser
      Ceradoc::Mirror::MirrorToCoreModel
      Ceradoc::Mirror::MarkReverseBuilder
      Ceradoc::Rst::Serializer::Serializers
      Ceradoc::Html::HtmlConverter
      Ceradoc::Html::Postprocessor
      Leptris::XML::XPath
      Leptris::HTML
      Lutaml::Xml::XmlAttribute
      Lutaml::Xml::EncodingNormalizer
      Lutaml::Xml::ParseSession
      Ceradoc::Markdown::Schema
      Ceradoc::Markdown::Schema::Definition
      Ceradoc::Markdown::Schema::Loader
      Ceradoc::Docx
      Ceradoc::Docx::Transform::ToCoreModel
      Uniword::DocumentFactory
      Uniword::FormatDetector
      Uniword::Infrastructure::ZipExtractor
      Uniword::Docx::Package
      Uniword::Docx::PartLoader
      Uniword::Docx::PartLoader::LoadContext
      Uniword::Docx::PartLoader::RawPartLoader
      Uniword::Docx::PartLoader::XmlModelLoader
      Uniword::Docx::JunkClassifier
    ].freeze
    private_constant :PRELOAD_CONSTANTS

    # Prepended to Ractor's singleton class so creating the first worker on
    # the main Ractor prepares the shared read-only tables it needs.
    module WorkerPreload
      def new(...)
        Ceradoc::RactorSupport.preload_workers!
        super
      end
    end

    class << self
      # Install the lazy worker-preload hook. No-op without Ractor or off
      # the main Ractor.
      def install_worker_preload_hook!
        return unless defined?(::Ractor)
        return unless main_ractor?
        return if ::Ractor.singleton_class.ancestors.include?(WorkerPreload)

        ::Ractor.singleton_class.prepend(WorkerPreload)
        nil
      end

      # Load the constants and seal the global read-only tables a worker
      # Ractor depends on. Runs at most once on the main Ractor, lazily
      # before the first worker is created. A plain `require 'ceradoc'`
      # does not pay for formats this process never uses.
      def preload_workers!
        return unless main_ractor?

        @preload_mutex ||= Mutex.new
        @preload_mutex.synchronize do
          return if @workers_preloaded

          preload_worker_dependencies
          @workers_preloaded = true
        end
        nil
      end

      # True once {preload_workers!} has completed on the main Ractor.
      def workers_preloaded?
        return false unless main_ractor?

        @workers_preloaded == true
      end

      # True in the main Ractor, and on runtimes without Ractor.
      def main_ractor?
        return true unless defined?(::Ractor)

        return ::Ractor.main? if RUBY_VERSION >= '3.4'

        ::Ractor.current.equal?(::Ractor.main)
      end

      # Deep-freeze +value+ so every Ractor can read it. Returns nil
      # when the value cannot be made shareable (a Proc capturing
      # unshareable state, an IO, ...).
      def shareable_copy(value)
        return value unless defined?(::Ractor)

        ::Ractor.make_shareable(value)
      rescue StandardError
        nil
      end

      # Make +block+ shareable so a method defined from it can be
      # called from non-main Ractors. Falls back to the plain block
      # when it captures unshareable state.
      def shareable_proc(block)
        return block unless defined?(::Ractor)

        ::Ractor.make_shareable(block)
      rescue StandardError
        block
      end

      # Define a method whose defining Proc is shareable.
      def define_shareable_method(target, name, &block)
        target.define_method(name, shareable_proc(block))
      end

      # The value stored under +key+ for the current Ractor, computing
      # and storing it with the block (or +default+) on first access.
      def fetch(key, default = UNDEFINED)
        bag = local_store
        return bag[key] if bag.key?(key)

        bag[key] = default.equal?(UNDEFINED) ? yield : default
      end

      # Store +value+ under +key+ for the current Ractor.
      def store(key, value)
        local_store[key] = value
      end

      private

      def preload_worker_dependencies
        Ceradoc::Native.preload
        Ceradoc::Html::Converters.ensure_converters_loaded
        PRELOAD_CONSTANTS.each { |name| Object.const_get(name) }
        Ceradoc::AsciiDoc::Serializer::ElementRegistry.seal!
        Ceradoc::Reference::Materializer::Registry.seal!
        Ceradoc::Native::LayerCatalog.seal!
      end

      def local_store
        if defined?(::Ractor)
          ::Ractor.current[STORE_KEY] ||= {}
        else
          Thread.current.thread_variable_get(STORE_KEY) ||
            Thread.current.thread_variable_set(STORE_KEY, {})
        end
      end
    end
  end
end
