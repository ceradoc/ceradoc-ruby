# frozen_string_literal: true

ceradoc_version_file = File.expand_path('../ceradoc/lib/ceradoc/version.rb', __dir__)
ceradoc_major = File.read(ceradoc_version_file)[/VERSION = '([^']+)'/, 1].split('.').first
adoc_version_file = File.expand_path('../ceradoc/lib/ceradoc/asciidoc/version.rb', __dir__)
adoc_version = File.read(adoc_version_file)[/VERSION = '([^']+)'/, 1]

Gem::Specification.new do |spec|
  spec.name = 'ceradoc-adoc'
  spec.version = adoc_version
  spec.authors = ['Ribose Inc.']
  spec.email = ['open.source@ribose.com']
  spec.summary = 'AsciiDoc support for Ceradoc (deprecated shim)'
  spec.description = 'Deprecated: AsciiDoc support ships in the ceradoc gem ' \
                     'from 3.0.23. Install ceradoc instead.'
  spec.homepage = 'https://github.com/ceradoc/ceradoc'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.3.0'
  spec.metadata['rubygems_mfa_required'] = 'true'
  spec.files = Dir.chdir(__dir__) { Dir['lib/**/*'] }
  spec.require_paths = ['lib']
  # Earlier ceradoc releases rely on the standalone frontend's own
  # serializers, whose bibliography output differs from the fixed one in
  # ceradoc 3.0.23. Require the release the shim delegates to.
  spec.add_dependency 'ceradoc', "~> #{ceradoc_major}.0", '>= 3.0.23'
end
