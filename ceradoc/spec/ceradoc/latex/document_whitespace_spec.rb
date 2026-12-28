# frozen_string_literal: true

require 'spec_helper'

# ceradoc/ceradoc-ruby#730: indentation in front of `\begin{document}` or
# `\end{document}` is layout. Reading it as text left a whitespace-only
# paragraph the serializer dropped on the next parse, and an indented
# `\begin{document}` line was swallowed by the preamble (which was then
# written twice).
RSpec.describe 'LaTeX document-structure whitespace' do
  def fixed_point(text)
    core1 = Ceradoc.parse(text, format: :latex)
    text1 = Ceradoc.serialize(core1, to: :latex)
    core2 = Ceradoc.parse(text1, format: :latex)
    [core1, text1, core2, Ceradoc.serialize(core2, to: :latex)]
  end

  it 'keeps no whitespace-only paragraph for an indented \\end{document}' do
    core1, text1, core2, text2 = fixed_point(
      "\\documentclass{article}\n\\begin{document}\n\nText\n  \\end{document}\n"
    )
    expect(core1.children.map(&:class)).to eq([Ceradoc::CoreModel::ParagraphBlock])
    expect(core1.children.first.content).to eq('Text')
    expect(Ceradoc::Diff.compare(core1, core2).changes).to eq([])
    expect(text1).to eq(text2)
  end

  it 'keeps the preamble whole for an indented \\begin{document}' do
    core1, text1, core2, text2 = fixed_point(
      "\\documentclass{article}\n  \\begin{document}\n\nText\n\\end{document}\n"
    )
    expect(text1.scan('\\begin{document}').size).to eq(1)
    expect(text1.scan('\\end{document}').size).to eq(1)
    expect(core1.children.map(&:class)).to eq([Ceradoc::CoreModel::ParagraphBlock])
    expect(Ceradoc::Diff.compare(core1, core2).changes).to eq([])
    expect(text1).to eq(text2)
  end

  it 'keeps an indented verbatim body inside the document' do
    core1, text1, core2, = fixed_point(
      "\\documentclass{article}\n  \\begin{document}\n\n\\begin{verbatim}\n{ a } \\command\n\\end{verbatim}\n\\end{document}\n"
    )
    expect(core1.children.map(&:class)).to eq([Ceradoc::CoreModel::SourceBlock])
    expect(Ceradoc::Diff.compare(core1, core2).changes).to eq([])
    expect(text1).to include('\\begin{verbatim}')
  end

  it 'still reads indented body text as the paragraph it is' do
    core = Ceradoc.parse("\\begin{document}\n\n  Text\n\\end{document}\n", format: :latex)
    expect(core.children.map(&:class)).to eq([Ceradoc::CoreModel::ParagraphBlock])
    expect(core.children.first.content).to eq('Text')
  end
end
