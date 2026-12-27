# frozen_string_literal: true

module Ceradoc
  module Roundtrip
    module Fuzz
      # Drops mutation steps that do not contribute to a finding (#715).
      #
      # Given the ordered indexes of the steps that produced a failure and a
      # predicate telling whether a step subset still reproduces the finding's
      # signature, it removes one step at a time — the lowest index first —
      # for as long as the finding survives.
      class Minimizer
        # @param reproduce [#call] (Array<Integer> step indexes) => Boolean
        def initialize(reproduce:)
          @reproduce = reproduce
        end

        # @param steps [Array<Integer>] step indexes in application order
        # @return [Array<Integer>] the retained step indexes, in order
        def minimize(steps)
          retained = steps.dup
          loop do
            droppable = retained.find { |step| @reproduce.call(retained - [step]) }
            return retained unless droppable

            retained -= [droppable]
          end
        end
      end
    end
  end
end
