#!/usr/bin/env ruby
# frozen_string_literal: true

# Renders the native-reach block of docs/_references/parity-vectors.adoc
# from the sealed vector manifest (roundtrip/vectors/manifest.yml). The
# block is generated, never edited: the manifest's `native_reach` states,
# per (format, layer), whether the pinned engine reaches the layer, and the
# page cannot drift from the sealed data.
#
#   ruby scripts/render_native_reach.rb \
#     --manifest roundtrip/vectors/manifest.yml \
#     --page docs/_references/parity-vectors.adoc
#
#   ruby scripts/render_native_reach.rb --manifest ... --page ... --check
#     exits 1 when the committed page does not match the rendered block
#
# Standard library only, so the docs workflow can run it without the bundle.

require 'yaml'

module RenderNativeReach
  # The reach key that names each layer, in the order the table lists them.
  LAYERS = {
    'parse' => 'Parse (format model)',
    'hub' => 'Hub (CoreModel)',
    'mirror' => 'Mirror (serializer)'
  }.freeze

  # The layer name each reach key counts (`<layer>/<format>` in the manifest).
  LAYER_NAMES = { 'parse' => 'format-model', 'hub' => 'hub', 'mirror' => 'mirror' }.freeze

  FORMAT_LABELS = {
    'asciidoc' => 'AsciiDoc',
    'cham' => 'CHAM',
    'docx' => 'DOCX',
    'html' => 'HTML',
    'latex' => 'LaTeX',
    'markdown' => 'Markdown',
    'odt' => 'ODT',
    'oscal' => 'OSCAL',
    'rst' => 'RST',
    'selagraph' => 'Selagraph'
  }.freeze

  # Formats with no parse lane at all: their row is not a (parse, hub)
  # pair of parse lanes, so the generic "what it proves" sentence would
  # misdescribe them.
  SERIALIZER_ONLY = {
    'oscal' => 'Serializer-only lane: the engine serializes the CoreModel hub to OSCAL ' \
               'catalog output (no parse lane). Proven by the shared OSCAL fixture in the ' \
               'shadow lane, not by corpus vectors.'
  }.freeze

  BEGIN_MARK = '// BEGIN native reach (generated from roundtrip/vectors/manifest.yml'
  END_MARK = '// END native reach'

  WHAT_IT_PROVES = {
    [true, true] => 'Cross-runtime parity at both layers: the engine\'s parse and its ' \
                    'CoreModel transform + serializer are compared with the Ruby lane, vector by vector.',
    [true, false] => 'Cross-runtime parity for the format model only. The hub vectors seal the Ruby ' \
                     'lane against itself until the hub lane is pinned (ceradoc/ceradoc-rs#31).',
    [false, true] => 'Cross-runtime parity for the hub layer only; there is no format-model lane ' \
                     'for it.',
    [false, false] => 'A regression net only: every vector seals the Ruby lane against itself.'
  }.freeze

  MIRROR_TEXT = ' The mirror layer compares the engine\'s CoreModel -> Mirror serializer with ' \
                'the Ruby lane.'

  # Per-format wording for the hub-only container lanes (both have no
  # format-model grammar, but only DOCX carries a serializer).
  FORMAT_PROVES = {
    'docx' => 'Cross-runtime parity for the hub layer only (a container format with no ' \
              'format-model grammar: the engine reads the package bytes to CoreModel and ' \
              'serializes CoreModel back to a package).',
    'odt' => 'Cross-runtime parity for the hub layer only (a container format with no ' \
             'format-model grammar: the engine reads the package bytes to CoreModel; ODT is ' \
             'input-only).'
  }.freeze

  module_function

  # The AsciiDoc table for the manifest's `native_reach`: one row per
  # format, a ✓/— per layer, what a vector for it proves, and the same
  # per-layer coverage lines every conformance runner prints.
  def table(reach, counts)
    lines = ['[cols="1,1,1,1,4",options="header"]', '|===',
             '|Format |Parse (format model) |Hub (CoreModel) |Mirror (serializer) |What a vector for it proves', '']
    reach.sort.each do |format, layers|
      parse = layers.fetch('parse')
      hub = layers.fetch('hub')
      mirror = layers.fetch('mirror', false)
      statement = SERIALIZER_ONLY.fetch(
        format, FORMAT_PROVES.fetch(format, WHAT_IT_PROVES.fetch([parse, hub]))
      )
      statement += MIRROR_TEXT if mirror
      proven_parts = [statement]
      proven_parts << coverage_line(format, 'parse', parse, counts)
      proven_parts << coverage_line(format, 'hub', hub, counts)
      proven_parts << coverage_line(format, 'mirror', mirror, counts) if layers.key?('mirror') && counts.fetch("mirror/#{format}", 0).positive?
      lines << "|#{FORMAT_LABELS.fetch(format, format)}"
      LAYERS.each_key do |layer|
        lines << "|#{layers.fetch(layer, false) ? '✓' : '—'}"
      end
      lines << "|#{proven_parts.join(" +\n")}"
      lines << ''
    end
    lines << '|==='
    lines.join("\n")
  end

  def coverage_line(format, layer, native, counts)
    layer_name = LAYER_NAMES.fetch(layer)
    count = counts.fetch("#{layer_name}/#{format}", 0)
    state = native ? 'covered (native lane' : 'not covered (no native lane'
    "`#{format}/#{layer_name}`: #{state}; #{count} vectors)"
  end

  # Replace the marked block of `page_text` with the rendered table.
  def rewrite(page_text, block)
    start_marker = page_text.lines.find { |line| line.start_with?(BEGIN_MARK) }
    raise "page carries no `#{BEGIN_MARK}` marker" unless start_marker

    end_index = page_text.index(END_MARK)
    raise "page carries no `#{END_MARK}` marker" unless end_index

    first = page_text.index(start_marker) + start_marker.length
    "#{page_text[0...first]}\n#{block}\n#{page_text[end_index..]}"
  end

  def render(manifest_path, page_path, check: false)
    manifest = YAML.safe_load_file(manifest_path)
    block = table(manifest.fetch('native_reach'), manifest.fetch('counts'))
    page = File.read(page_path)
    rendered = rewrite(page, block)
    return true if rendered == page

    if check
      warn "#{page_path}: native reach block differs from #{manifest_path} " \
           '(run `rake roundtrip:vectors:reach`)'
      return false
    end
    File.write(page_path, rendered)
    puts "rendered #{page_path} from #{manifest_path}"
    true
  end

  def run(argv)
    paths = {}
    check = false
    until argv.empty?
      flag = argv.shift
      case flag
      when '--manifest', '--page' then paths[flag.delete_prefix('--').to_sym] = argv.shift
      when '--check' then check = true
      else raise "unknown argument #{flag.inspect}"
      end
    end
    raise 'usage: render_native_reach.rb --manifest <path> --page <path> [--check]' unless paths.keys.size == 2

    render(paths[:manifest], paths[:page], check: check)
  end
end

exit(RenderNativeReach.run(ARGV) ? 0 : 1) if $PROGRAM_NAME == __FILE__
