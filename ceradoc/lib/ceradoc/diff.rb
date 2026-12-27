# frozen_string_literal: true

module Ceradoc
  # Semantic document diff (#707).
  #
  # Compares two documents at the CoreModel level, so the answer is about
  # meaning rather than bytes: reformatting, rewrapping or converting a
  # document does not by itself produce changes, and the two sides may come
  # from different formats because every format lands on CoreModel.
  #
  #   report = Ceradoc::Diff.compare(old_text, new_text,
  #                                  from_a: :asciidoc, from_b: :asciidoc)
  #   report.changed?       # => true
  #   report.changes.first  # => #<Ceradoc::Diff::Change ...>
  #   report.to_json        # generated lutaml mapping
  #
  # Both sides are accepted as CoreModels, as source text (pass from_a /
  # from_b) or as file paths (format detected from the extension, or given
  # by from_a / from_b).
  #
  # == Matching
  #
  # The children of every container (sections, blocks, list items, table
  # rows, table cells) are aligned with a longest-common-subsequence over a
  # cheap key — element class plus its text. Aligned pairs recurse; an
  # unaligned pair of the same class is `changed`; an identical key left
  # out of order is `moved`; what remains is `added` or `removed`. Inline
  # content stays part of its parent's own attributes, so a changed
  # paragraph is one change at the paragraph path.
  #
  # == Paths
  #
  # A path is `/`-separated segments `name[n]`: `name` is the spelling the
  # query API matches ({Ceradoc::Query.element_name}) and `n` is the
  # 1-based ordinal among like-named siblings. `section[1]/paragraph[2]`
  # is the second paragraph of the first section. A change's path indexes
  # the NEW document (the OLD one for `removed`; `from_path` carries the
  # OLD path for `moved`). {Diff.resolve} returns the element a path
  # addresses.
  module Diff
    autoload :Change, "#{__dir__}/diff/change"
    autoload :Comparator, "#{__dir__}/diff/comparator"
    autoload :Alignment, "#{__dir__}/diff/alignment"
    autoload :Lcs, "#{__dir__}/diff/lcs"
    autoload :Path, "#{__dir__}/diff/path"
    autoload :Report, "#{__dir__}/diff/report"
    autoload :Slots, "#{__dir__}/diff/slots"
    autoload :Summary, "#{__dir__}/diff/summary"

    class << self
      # Compare two documents semantically.
      #
      # @param old_document [CoreModel::Base, String] old side: a CoreModel,
      #   source text (pass from_a) or a file path
      # @param new_document [CoreModel::Base, String] new side
      # @param from_a [Symbol, String, nil] format of +old_document+
      # @param from_b [Symbol, String, nil] format of +new_document+
      # @param context [Ceradoc::Context]
      # @return [Ceradoc::Diff::Report]
      def compare(old_document, new_document, from_a: nil, from_b: nil, context: Ceradoc.context)
        Comparator.new.compare(core(old_document, from_a, context), core(new_document, from_b, context))
      end

      # The element a diff path addresses in +document+.
      #
      # @param document [CoreModel::Base]
      # @param path [String] a path as emitted on {Change#path}
      # @return [CoreModel::Base, nil] the addressed element, nil when the
      #   path does not resolve in +document+
      def resolve(document, path)
        Path.resolve(document, path)
      end

      private

      # Coerce one side to a CoreModel: a CoreModel passes through, a file
      # path is parsed in its detected format, anything else is source text
      # of the +format+ given.
      def core(input, format, context)
        return input if input.is_a?(CoreModel::Base)

        format = context.normalize_format(format) if format
        return Pipeline.parse_file(input, format: format, context: context) if path?(input)
        raise ArgumentError, 'text input needs a format (from_a/from_b)' unless format

        Pipeline.parse(input, format: format, context: context)
      end

      def path?(input)
        input.is_a?(String) && File.exist?(input)
      rescue ArgumentError
        false
      end
    end
  end
end
