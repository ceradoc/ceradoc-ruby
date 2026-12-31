# frozen_string_literal: true

require 'spec_helper'

# Selagraph method-call arguments (ceradoc-ruby#791): in an interpretive
# document an argument value is evaluated against the caller's context and
# the evaluated result is carried beside the source spelling, so the
# document still round-trips byte for byte.
RSpec.describe 'Selagraph method-call arguments' do
  def evaluate(source, **options)
    Ceradoc::Selagraph.evaluate(source, **options)
  end

  def serialize(document)
    Ceradoc::Selagraph::Serializer.serialize(document)
  end

  def arguments_of(document)
    call = Ceradoc::Selagraph::Tree.collect(document, Ceradoc::Selagraph::Model::MethodCall).first
    Array(call.arguments).to_h { |argument| [argument.name || argument.value, argument] }
  end

  let(:source) do
    <<~SEL
      mode: interpretive

      ~~ Outer
      type: iso-standard.clause

      ~~~ Inner
      type: iso-standard.clause

      iso-standard.note(from: this.title, upward: parent.title, top: root.type, literal: ISO, number: 42, label: "At { this.title }")
    SEL
  end

  it 'evaluates named arguments against the enclosing context' do
    document = evaluate(source).document
    args = arguments_of(document)

    expect(args['from'].evaluated).to eq('Inner')
    expect(args['upward'].evaluated).to eq('Outer')
    expect(args['top'].evaluated).to eq('document')
  end

  it 'keeps plain words and numbers as literals' do
    args = arguments_of(evaluate(source).document)

    expect(args['literal'].evaluated).to eq('ISO')
    expect(args['number'].evaluated).to eq('42')
  end

  it 'evaluates an interpolation inside an argument value' do
    args = arguments_of(evaluate(source).document)

    expect(args['label'].evaluated).to eq('"At Inner"')
    expect(args['label'].value).to eq('"At { this.title }"')
  end

  it 'evaluates positional arguments' do
    text = "mode: interpretive\n\n~~ Outer\niso-standard.note(this.title, :normative)\n"
    call = Ceradoc::Selagraph::Tree.collect(evaluate(text).document,
                                            Ceradoc::Selagraph::Model::MethodCall).first

    expect(call.arguments.map(&:evaluated)).to eq(['Outer', ':normative'])
    expect(call.arguments.map(&:value)).to eq(['this.title', ':normative'])
  end

  it 'preserves the source spelling on the round trip' do
    result = evaluate(source)
    document = result.document
    args = arguments_of(document)

    expect(args['from'].value).to eq('this.title')
    expect(args['label'].value).to eq('"At { this.title }"')
    expect(serialize(document)).to include(
      'iso-standard.note(from: this.title, upward: parent.title, top: root.type, ' \
      'literal: ISO, number: 42, label: "At { this.title }")'
    )
  end

  it 'reports an unresolved path and leaves the spelling in place' do
    text = "mode: interpretive\n\n~~ Scope\niso-standard.note(from: this.foreword)\n"
    result = evaluate(text)
    call = Ceradoc::Selagraph::Tree.collect(result.document,
                                            Ceradoc::Selagraph::Model::MethodCall).first

    expect(result.diagnostics.map(&:code)).to eq([:unresolved_path])
    expect(result.diagnostics.first.path).to eq('this.foreword')
    expect(call.arguments.first.value).to eq('this.foreword')
    expect(call.arguments.first.evaluated).to be_nil
    expect(serialize(result.document)).to include('iso-standard.note(from: this.foreword)')
  end

  it 'reports an unresolved path inside an interpolation argument' do
    text = "mode: interpretive\n\n~~ Scope\niso-standard.note(label: \"At { missing.path }\")\n"
    result = evaluate(text)

    expect(result.diagnostics.map(&:code)).to eq([:unresolved_path])
    expect(result.diagnostics.first.path).to eq('missing.path')
  end

  it 'evaluates review annotation arguments in the caller context' do
    text = <<~SEL
      mode: interpretive

      ~~ Scope

      review(name: ISO, from: this.title) {
      Note.
      }
    SEL
    result = evaluate(text)
    review = Ceradoc::Selagraph::Tree.collect(result.document,
                                              Ceradoc::Selagraph::Model::ReviewAnnotation).first

    expect(result.diagnostics).to eq([])
    expect(review.arguments.map { |argument| [argument.name, argument.evaluated] })
      .to eq([%w[name ISO], %w[from Scope]])
    expect(serialize(result.document)).to include('review(name: ISO, from: this.title)')
  end

  it 'leaves arguments as written in a markup document' do
    text = "~~ Scope\niso-standard.note(from: this.title)\n"
    result = evaluate(text)
    call = Ceradoc::Selagraph::Tree.collect(result.document,
                                            Ceradoc::Selagraph::Model::MethodCall).first

    expect(result.mode).to eq('markup')
    expect(call.arguments.first.evaluated).to be_nil
    expect(serialize(result.document)).to eq(text)
  end
end
