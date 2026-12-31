# frozen_string_literal: true

module Ceradoc
  module Selagraph
    module Lint
      # SEL004 — a section typed with a declared type conforms to it: its
      # title requirement, the content its type requires and the content
      # its type allows. Severity: error (a section that breaks its declared
      # type's content model is not the section the vocabulary describes).
      #
      # The rule is the shared {Ceradoc::Selagraph::Conformance} checker the
      # evaluator's diagnostics and the generic Validation schema also read,
      # bound to the document's vocabulary or to a vocabulary supplied by
      # the caller (`Ceradoc::Selagraph::Lint.rules_for(vocabulary)`).
      class Conformance < Ceradoc::Lint::Rule
        rule_id 'SEL004'
        applies_to :selagraph

        SEVERITY = 'error'

        def initialize(vocabulary: nil)
          super()
          @vocabulary = vocabulary
        end

        def check(document, path)
          vocabulary = @vocabulary || Ceradoc::Selagraph::Vocabulary.build(
            nodes(document).grep(Ceradoc::Selagraph::Model::ModuleDeclaration)
          )
          Ceradoc::Selagraph::Conformance.new(vocabulary).violations(document).map do |violation|
            build_diagnostic(path: path, severity: SEVERITY, message: violation.message)
          end
        end

        private

        def nodes(document)
          Ceradoc::Lint::Walker.nodes(document)
        end
      end
    end
  end
end
