# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Ceradoc::Html complex document rendering' do
  let(:document) do
    CoreModel::DocumentElement.new(
      title: 'Complex',
      children: [
        CoreModel::CommentLine.new(text: 'hidden top-level note'),
        CoreModel::SectionElement.new(
          title: 'Introduction',
          level: 1,
          children: [
            CoreModel::ParagraphBlock.new(children: [
                                            CoreModel::TextContent.new(text: 'Before '),
                                            CoreModel::BoldElement.new(content: 'bold'),
                                            CoreModel::CommentLine.new(text: 'hidden inline note'),
                                            CoreModel::TextContent.new(text: ' after')
                                          ]),
            CoreModel::AnnotationBlock.new(
              annotation_type: 'note',
              children: [CoreModel::ParagraphBlock.new(content: 'Admonition body')]
            ),
            CoreModel::ListBlock.new(
              marker_type: 'unordered',
              items: [
                CoreModel::ListItem.new(content: 'first item'),
                CoreModel::ListItem.new(children: [
                                          CoreModel::TextContent.new(text: 'second item'),
                                          CoreModel::CommentLine.new(text: 'hidden item note')
                                        ])
              ]
            ),
            CoreModel::Table.new(rows: [
                                   CoreModel::TableRow.new(
                                     header: true,
                                     cells: [CoreModel::TableCell.new(content: 'Head', header: true)]
                                   ),
                                   CoreModel::TableRow.new(cells: [
                                                             CoreModel::TableCell.new(children: [
                                                                                        CoreModel::TypedLine.new(text: 'raw <cell>'),
                                                                                        CoreModel::CommentLine.new(text: 'hidden cell note')
                                                                                      ])
                                                           ])
                                 ])
          ]
        )
      ]
    )
  end

  let(:html) { Ceradoc::Html.serialize_static(document) }

  it 'renders every nested node as HTML without Ruby object dumps' do
    expect(html).not_to include('Ceradoc::CoreModel')
    expect(html).not_to include('#&lt;')
    expect(html).not_to include('#<')
  end

  it 'keeps the nested block structure and visible text' do
    expect(html).to include('<section')
    expect(html).to include('<h2>Introduction</h2>')
    expect(html).to include('Before ')
    expect(html).to include('<strong>bold</strong>')
    expect(html).to include('Admonition body')
    expect(html).to include('<ul')
    expect(html).to include('first item')
    expect(html).to include('second item')
    expect(html).to include('<table')
    expect(html).to include('<thead>')
    expect(html).to include('<th>Head</th>')
    expect(html).to include('raw &lt;cell&gt;')
  end

  it 'does not render comment lines' do
    expect(html).not_to include('hidden top-level note')
    expect(html).not_to include('hidden inline note')
    expect(html).not_to include('hidden item note')
    expect(html).not_to include('hidden cell note')
  end

  it 'renders the body run of a typed block instead of an empty block' do
    typed = CoreModel::TypedBlock.new(
      type_name: 'table',
      body: [
        CoreModel::TypedLine.new(text: '| Defect |'),
        CoreModel::TypedLine.new(text: '| Broken |')
      ]
    )
    typed_document = CoreModel::DocumentElement.new(children: [typed])
    output = Ceradoc::Html.serialize_static(typed_document)

    expect(output).to include('| Defect |')
    expect(output).to include('| Broken |')
    expect(output).not_to include('Ceradoc::CoreModel')
  end
end
