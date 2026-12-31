# frozen_string_literal: true

module Ceradoc
  module Selagraph
    # Evaluates the argument values of a method call or review annotation in
    # an interpretive document.
    #
    # An argument value that reads as an expression (a path, a call, a
    # literal) is evaluated against the caller's context; a `{ expr }` run
    # inside a value is an interpolation; plain words and literal symbols
    # (`:normative`, `below|above`) stay as written. The resolved value is
    # returned on the rebuilt {Model::Argument} in `evaluated`, while
    # `value` keeps the source spelling the serializer writes back. An
    # unresolved path is reported as an `unresolved_path` diagnostic.
    class ArgumentEvaluator
      AXES = %w[this parent root doc types modules].freeze

      def initialize(expressions:, diagnostics:)
        @expressions = expressions
        @diagnostics = diagnostics
      end

      def evaluate(arguments, context)
        Array(arguments).map { |argument| evaluate_argument(argument, context) }
      end

      private

      def evaluate_argument(argument, context)
        source = argument.value.to_s
        return argument if source.empty?

        evaluated = evaluate_value(source, context)
        return argument if evaluated.nil? || evaluated == argument.evaluated

        rebuild_argument(argument, evaluated)
      end

      def evaluate_value(source, context)
        if source.include?('{')
          evaluate_interpolations(source, context)
        else
          evaluate_expression(source, context)
        end
      end

      # `{ expr }` runs inside an argument value resolve against the same
      # context as a document interpolation.
      def evaluate_interpolations(source, context)
        source.gsub(/\{([^{}]*)\}/) do |match|
          expression_source = Regexp.last_match(1).strip
          next match if expression_source.empty?

          expression = parse_expression(expression_source)
          next match if expression.nil?

          before = @diagnostics.length
          value = @expressions.evaluate(expression, context)
          if value.empty?
            report_unresolved("{ #{expression_source} }", expression_source) if @diagnostics.length == before
            match
          else
            value.to_s
          end
        end
      end

      # An unresolved multi-step/axis path is reported; an unresolved bare
      # word is a literal, not a path.
      def evaluate_expression(source, context)
        expression = parse_expression(source)
        return source if expression.nil?

        if expression.is_a?(Model::PathExpression) && bare_path_literal?(expression)
          before = @diagnostics.length
          value = @expressions.evaluate(expression, context)
          return value.to_s unless value.empty?
          return source if @diagnostics.length == before

          return nil
        end

        before = @diagnostics.length
        value = @expressions.evaluate(expression, context)
        return value.to_s unless value.empty?

        if @diagnostics.length == before && (expression.is_a?(Model::PathExpression) ||
                                            expression.is_a?(Model::CallExpression))
          report_unresolved(source, source)
        end
        nil
      end

      def bare_path_literal?(expression)
        steps = Array(expression.steps)
        steps.size == 1 && Array(steps.first.predicates).empty? &&
          !AXES.include?(steps.first.name)
      end

      def parse_expression(source)
        Expression::Parser.parse(source)
      rescue Expression::ParseError
        nil
      end

      def report_unresolved(display, path)
        @diagnostics << Diagnostic.new(code: :unresolved_path,
                                       message: "unresolved path: #{display}",
                                       path: path)
      end

      def rebuild_argument(argument, evaluated)
        attributes = {}
        argument.class.attributes.each_key do |name|
          next if name == :model_type

          attributes[name] = argument.public_send(name)
        end
        argument.class.new(**attributes, evaluated: evaluated)
      end
    end
  end
end
