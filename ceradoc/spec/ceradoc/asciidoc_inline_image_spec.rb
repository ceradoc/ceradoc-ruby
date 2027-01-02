# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'AsciiDoc image target paths' do
  def collect_nodes(node, wanted, out = [], seen = {}.compare_by_identity)
    return out unless node.is_a?(Ceradoc::CoreModel::Base)
    return out if seen[node]

    seen[node] = true
    out << node if node.is_a?(wanted)
    node.class.attributes.each_key do |name|
      Array(node.public_send(name)).each do |child|
        collect_nodes(child, wanted, out, seen) if child.is_a?(Ceradoc::CoreModel::Base)
      end
    end
    out
  end

  it 'keeps a non-ASCII path in inline and block image macros' do
    path = 'Figure-017/Cubic_Bézier_curves_generated_by_the_v_operator.svg'
    core = Ceradoc::AsciiDoc.parse_to_core(<<~ADOC)
      = T

      image:#{path}["alt inline"]

      image::#{path}["alt block"]
    ADOC

    images = collect_nodes(core, Ceradoc::CoreModel::Image)
    expect(images.size).to eq(2)
    expect(images.map(&:src)).to all(eq(path))
    expect(images.map(&:inline)).to eq([true, false])
    texts = collect_nodes(core, Ceradoc::CoreModel::TextElement).map(&:content)
    texts += collect_nodes(core, Ceradoc::CoreModel::TextContent).map(&:text)
    expect(texts).not_to include(
      'ézier_curves_generated_by_the_v_operator.svg["alt inline"]'
    )
  end

  it 'stops an inline image path at whitespace or the attribute list' do
    core = Ceradoc::AsciiDoc.parse_to_core(
      "= T\n\nimage:img/café.svg[Inline] tail\n"
    )
    images = collect_nodes(core, Ceradoc::CoreModel::Image)
    expect(images.map(&:src)).to eq(['img/café.svg'])
    expect(images.first.inline).to be(true)
  end
end
