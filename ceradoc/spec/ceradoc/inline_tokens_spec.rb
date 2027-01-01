# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'CoreModel inline tokens' do
  it 'exposes structured tokens without flattening emphasis or hard breaks' do
    core = Ceradoc.parse("Hello *bold* and `code` +\nnext [[a]] stem:[x+y]\n",
                         format: :asciidoc)
    paragraph = core.children.first
    tokens = paragraph.inline_tokens

    expect(tokens.map(&:kind)).to include('text', 'bold', 'monospace',
                                          'hard_line_break', 'stem')
    bold = tokens.find { |token| token.kind == 'bold' }
    expect(bold.text).to eq('bold')
    expect(bold.leaf?).to be(true)
    expect(bold.source_line).to eq(1)

    hard_break = tokens.find { |token| token.kind == 'hard_line_break' }
    expect(hard_break.text).to eq("\n")

    stem = tokens.find { |token| token.kind == 'stem' }
    expect(stem.text).to eq('x+y')
    expect(stem.stem_type).to be_a(String)
  end

  it 'recurses into nested inline elements with open and close tokens' do
    inner = Ceradoc::CoreModel::ItalicElement.new(content: 'inner')
    bold = Ceradoc::CoreModel::BoldElement.new(content: 'outer', nested_elements: [inner])
    tokens = bold.inline_tokens

    expect(tokens.map { |token| [token.kind, token.role, token.text, token.depth] }).to eq(
      [
        ['bold', 'open', nil, 0],
        ['text', 'leaf', 'outer', 1],
        ['italic', 'leaf', 'inner', 1],
        ['bold', 'close', nil, 0]
      ]
    )
  end

  it 'exposes table cell content tokens with source lines' do
    core = Ceradoc.parse("|===\n| cell *bold* +\nline two\n|===\n", format: :asciidoc)
    table = core.children.first
    cell = table.rows.first.cells.first
    tokens = cell.inline_tokens

    expect(tokens.map(&:kind)).to include('text', 'bold')
    expect(tokens.find { |token| token.kind == 'bold' }.text).to eq('bold')
    expect(tokens.all? { |token| token.source_line.nil? || token.source_line.is_a?(Integer) }).to be(true)
  end
end
