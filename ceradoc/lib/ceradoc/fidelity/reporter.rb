# frozen_string_literal: true

module Ceradoc
  module Fidelity
    # Computes a {Report} from an actual conversion (#708).
    #
    # The output the target serializer produced is re-parsed with
    # {Ceradoc::Pipeline.parse} and compared with the source CoreModel by
    # {Ceradoc::Diff.compare}; every change the diff reports is a loss of
    # the conversion:
    #
    # `removed`:: `dropped` — the target output no longer carries the element
    # `changed`:: `downgraded` — the element came back different
    # `moved`:: `downgraded` — the element came back reordered
    # `added`:: `added` — an element only the target output has
    #
    # A record exists only when the conversion actually changed something.
    # When the output cannot be re-parsed the report says so: `lossless`
    # is nil and `note` carries the reason — nothing is guessed.
    class Reporter
      # @param context [Ceradoc::Context]
      def initialize(context = Ceradoc.context)
        @context = context
      end

      # @param source [CoreModel::Base] the CoreModel the conversion started from
      # @param output [String, Object] what the target serializer produced
      # @param from [Symbol, String] source format name
      # @param to [Symbol, String] target format name
      # @return [Report]
      def report(source, output, from:, to:)
        target, note = reparse(output, to)
        return unknown_report(from, to, note) if target.nil?

        changes = Diff.compare(source, target).changes
        losses = changes.map { |change| loss_for(change, source, to) }
        Report.new(source_format: from.to_s, target_format: to.to_s,
                   lossless: Report.lossless_for(losses), losses: losses)
      end

      private

      # Re-parse the target output to its CoreModel.
      #
      # @return [Array(Object, String)] the CoreModel and nil, or nil and
      #   the note saying why the output cannot be re-parsed
      def reparse(output, to)
        return [nil, "format #{to} has no parser"] unless @context.parse_format?(to)
        return [nil, "the #{to} serializer produced a #{output.class}, not text"] unless output.is_a?(String)

        [Pipeline.parse(output, format: to, context: @context), nil]
      rescue UnsupportedFormatError => e
        [nil, "the #{to} output cannot be re-parsed: #{e.message}"]
      rescue ParseError => e
        [nil, "re-parsing the #{to} output failed: #{e.message}"]
      end

      def unknown_report(from, to, note)
        Report.new(source_format: from.to_s, target_format: to.to_s,
                   lossless: nil, losses: [], note: note)
      end

      def loss_for(change, source, to)
        case change.kind
        when 'removed'
          loss(change, source_line(source, change.path, change.element_class),
               'dropped', "not present in the re-parsed #{to} output#{with_text('was', change.before)}")
        when 'changed'
          loss(change, source_line(source, change.path, change.element_class),
               'downgraded', "changed in the re-parsed #{to} output#{change_detail(change)}")
        when 'moved'
          loss(change, source_line(source, change.from_path, change.element_class),
               'downgraded',
               "reordered in the re-parsed #{to} output (moved from #{change.from_path})")
        else
          loss(change, nil, 'added',
               "present only in the re-parsed #{to} output#{detail(change.after)}")
        end
      end

      def loss(change, source_line, treatment, reason)
        Loss.new(path: change.path, element_class: change.element_class,
                 source_line: source_line, treatment: treatment, reason: reason)
      end

      # The source line of the element a path addresses, when the path
      # resolves to an element of the reported class in the source model.
      def source_line(source, path, element_class)
        element = Diff.resolve(source, path)
        return nil unless element
        return nil unless CoreModel.demodulized_name(element.class) == element_class

        element.source_line
      end

      def change_detail(change)
        return ': attributes differ' if change.before == change.after

        ": #{quote(change.before)} → #{quote(change.after)}"
      end

      def with_text(label, text)
        return '' if text.nil? || text.empty?

        " (#{label} #{quote(text)})"
      end

      def detail(text)
        return '' if text.nil? || text.empty?

        ": #{quote(text)}"
      end

      def quote(text)
        "\"#{text}\""
      end
    end
  end
end
