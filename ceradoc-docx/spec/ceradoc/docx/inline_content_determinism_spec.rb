# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'
require 'spec_helper'

# ceradoc/ceradoc-ruby#745: inline Image and FootnoteReference children
# flatten into the enclosing block's `content` through their
# deterministic display text (Image alt, FootnoteReference `[^id]`) —
# never Object#to_s, whose heap address made parse_to_core's JSON
# differ between two parses of the same document.
RSpec.describe 'DOCX inline content determinism' do
  let(:tmpdir) { Dir.mktmpdir }

  let(:minimal_png) do
    png = "\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00" \
          "\x90wS\xde\x00\x00\x00\x0cIDATx\x9cc\xf8\x0f\x00\x00\x01\x01\x00\x05\x18\xd8N\x00" \
          "\x00\x00\x00IEND\xAEB`\x82".b
    path = File.join(tmpdir, 'inline_image.png')
    File.binwrite(path, png)
    path
  end

  after { FileUtils.remove_entry(tmpdir) }

  def footnoted_document
    builder = Uniword::Builder::DocumentBuilder.new
    builder.paragraph do |p|
      p << 'Body with note '
      p << builder.footnote('the note body')
      p << ' end.'
    end
    builder.build
  end

  def inline_image_document
    builder = Uniword::Builder::DocumentBuilder.new
    builder.paragraph do |p|
      p << 'Before '
      p << Uniword::Builder::ImageBuilder.create_run(builder, minimal_png, alt_text: 'Alt text')
      p << ' after'
    end
    builder.build
  end

  def expect_deterministic(document, expected_content)
    first = Ceradoc::Docx.parse_to_core(document)
    second = Ceradoc::Docx.parse_to_core(document)

    expect(first.to_json).to eq(second.to_json)
    expect(first.to_json).not_to include('#<')
    expect(first.to_json).not_to match(/0x[0-9a-f]+/)
    expect(first.children.first.content).to eq(expected_content)
  end

  it 'flattens an inline FootnoteReference to its [^id] marker' do
    expect_deterministic(footnoted_document, 'Body with note [^1] end.')
  end

  it 'flattens an inline Image to its alt text' do
    expect_deterministic(inline_image_document, 'Before inline_image after')
  end
end
