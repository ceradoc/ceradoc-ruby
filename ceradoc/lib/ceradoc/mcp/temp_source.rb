# frozen_string_literal: true

require 'tmpdir'

module Ceradoc
  module Mcp
    # A transient source file for the library entry points that take a
    # path (Lint.run, Ceradoc.validate_file): MCP tools receive document
    # text, those entry points read files, and this adapter owns the gap.
    #
    # The temp file carries the format's own extension from the format
    # registry, so extension-based format detection inside the graph
    # nodes agrees with the explicit format the tool was asked for.
    class TempSource
      class << self
        # Yield the path of a temp file holding +text+ in +format+.
        #
        # @param text [String] document text
        # @param format [Symbol] normalized format
        # @yieldparam path [String] absolute path of the temp file
        def with(text, format)
          Dir.mktmpdir('ceradoc-mcp') do |dir|
            path = File.join(dir, "document#{extension(format)}")
            File.write(path, text)
            yield path
          end
        end

        # The canonical extension of a registered format (".adoc" for
        # asciidoc), from the registry's own declaration.
        #
        # @param format [Symbol] normalized format
        # @return [String]
        def extension(format)
          options = Ceradoc.context.registry.options_for(format) || {}
          Array(options[:extensions]).first || ".#{format}"
        end
      end
    end
  end
end
