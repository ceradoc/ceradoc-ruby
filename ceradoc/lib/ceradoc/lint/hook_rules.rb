# frozen_string_literal: true

module Ceradoc
  module Lint
    # Diagnostics emitted by {Ceradoc::Hooks} when a plugin hook fails
    # during invocation. The diagnostic names the hook, its hook point,
    # the failure and the hook callback's source location.
    #
    #   HOOK001  a hook callback raised an exception
    module HookRules
      class HookFailed < Rule
        rule_id 'HOOK001'
        applies_to :hooks
      end

      RULES = [HookFailed].freeze

      class << self
        def diagnostic(rule, hook_point:, hook_id:, error:, source:, line: nil)
          message = "hook #{hook_id} (#{hook_point}) failed: " \
                    "#{error.class}: #{error.message}"
          diagnostic = rule.new.build_diagnostic(
            path: source || '<hook>',
            message: message,
            line: line,
            severity: 'error'
          )
          diagnostic.params = [
            MessageParam.new(name: 'hook_id', value: hook_id.to_s),
            MessageParam.new(name: 'hook_point', value: hook_point.to_s),
            MessageParam.new(name: 'error_class', value: error.class.name.to_s),
            MessageParam.new(name: 'error_message', value: error.message.to_s)
          ]
          diagnostic
        end
      end
    end
  end
end
