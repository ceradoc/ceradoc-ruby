# frozen_string_literal: true

module Ceradoc
  module ExternalReferences
    # Built-in syntax-validating hooks for structured data refs.
    module Validators
      autoload :Yaml, "#{__dir__}/validators/yaml"
      autoload :Json, "#{__dir__}/validators/json"
    end
  end
end
