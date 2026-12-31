# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ceradoc::Markdown::Transform::ToCoreModel do
  describe '.transform' do
    it 'marks a kramdown comment extension block with its raw delimiter' do
      core = Ceradoc.parse("{::comment}\nhidden\n{:/comment}\n", format: :markdown)

      comment = core.children.first
      expect(comment).to be_a(Ceradoc::CoreModel::CommentBlock)
      expect(comment.content).to eq("\nhidden\n")
      expect(comment.delimiter_type).to eq(described_class::COMMENT_EXTENSION_DELIMITER)
    end

    it 'does not mark a comment block from another format' do
      core = Ceradoc.parse("////\nhidden\n////\n", format: :asciidoc)

      expect(core.children.first).to be_a(Ceradoc::CoreModel::CommentBlock)
      expect(core.children.first.delimiter_type).to be_nil
    end

    it 'aligns tab-after-marker list item text with the item content' do
      core = Ceradoc.parse("* \t  \tsome text\n", format: :markdown)

      item = core.children.first.items.first
      expect(item.content).to eq('some text')
      expect(Array(item.children).map(&:text).join).to eq('some text')
    end

    it 'keeps the child text of a list item with escaped markup unchanged' do
      core = Ceradoc.parse("* \\[and\\] another\n", format: :markdown)

      item = core.children.first.items.first
      expect(item.content).to eq('\\[and\\] another')
      expect(Array(item.children).map(&:text).join).to eq('[and] another')
    end
  end
end
