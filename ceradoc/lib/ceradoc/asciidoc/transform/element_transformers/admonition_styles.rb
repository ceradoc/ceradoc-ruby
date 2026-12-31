# frozen_string_literal: true

module Ceradoc
  module AsciiDoc
    module Transform
      module ElementTransformers
        # Admonition style registry. Single source of truth for "which
        # positional attribute names map to an admonition block."
        #
        # Built-in AsciiDoc admonition styles are always recognized. Callers
        # can register additional styles (e.g. +DANGER+, +SAFETY+) without
        # modifying dispatch code — the registry is consulted by every
        # block-form transformer that needs to decide between an admonition
        # and the block's native type.
        module AdmonitionStyles
          # Generic `[admonition]` (capitalized as ADMONITION by
          # +canonicalize+) is the spec-defined generic admonition style.
          # It is rarely used directly but exists in the AsciiDoc spec;
          # treating it as a real admonition prevents it from collapsing
          # to an ExampleBlock when applied to a delimited block.
          #
          # The built-in list lives in the shared convention table (#804);
          # runtime extensions go through the same per-Ractor registry.
          BUILTIN = Ceradoc::Conventions.default_registry
                                        .fetch(:asciidoc, :admonition_styles)

          class << self
            # True if +style+ (case-insensitive) is a known admonition style.
            def admonition?(style)
              return false if style.nil?

              Ceradoc::Conventions.known?(:asciidoc, :admonition_styles, style)
            end

            # Canonical uppercase form for +style+, or nil if unknown.
            # Single source of truth for the canonical casing used in
            # CoreModel::AnnotationBlock#annotation_type and AsciiDoc
            # round-trip output.
            def canonicalize(style)
              return nil unless admonition?(style)

              style.to_s.upcase
            end

            # All registered style names (BUILTIN + custom), lowercased.
            def all_styles
              styles = Ceradoc::Conventions.fetch(:asciidoc, :admonition_styles)
              styles || BUILTIN
            end

            # Register an additional admonition style. Open for extension.
            def register(style)
              Ceradoc::Conventions.register(
                :asciidoc, layer: :admonition_styles,
                           admonition_styles: [style.to_s.downcase]
              )
              self
            end

            # Reset this Ractor's convention registry. Intended for specs.
            def reset!
              Ceradoc::Conventions.reset!
              self
            end

            # Styles supplied by extensions beyond the built-in list.
            def custom
              all_styles - BUILTIN
            end
          end
        end
      end
    end
  end
end
