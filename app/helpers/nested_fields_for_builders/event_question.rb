# frozen_string_literal: true

#  Copyright (c) 2026, Schweizer Alpen-Club. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

module NestedFieldsForBuilders
  class EventQuestion < NestedFieldsForBuilder
    self.stimulus_controller = "events--question-template-nested-form"
    self.container_html_options = {class: "accordion", data: {controller: "sortable"}}

    def build(admin:, &block)
      add_button = Dropdown::Event::QuestionAdd.new(template, @form.object.groups.first,
        @form.object, admin:).to_s
      templates = new_record_template(partial_name, model_object: new_question(admin:), &block) +
        new_record_template("event/questions/template_fields",
          model_object: new_question(admin:),
          target: "questionTemplateFormTemplate")

      build_nested_form(add_button:, templates:, &block)
    end

    private

    def render_block_or_partial(fields, partial_name, &block)
      body_id = fields.field_id(:body)

      content_tag(:div, class: "accordion-item mb-3") do
        accordion_header(fields.object, body_id) +
          position_field(fields) +
          content_tag(:div, id: body_id, class: "accordion-collapse collapse show border-top") do
            content_tag(:div, super, class: "accordion-body")
          end
      end
    end

    def accordion_header(question, body_id)
      content_tag(:div, class: "accordion-header d-flex align-items-center bg-light") do
        sort_handle + toggle_button(question, body_id)
      end
    end

    def sort_handle
      content_tag(
        :span,
        template.icon(:"grip-vertical"),
        class: "px-3 text-secondary",
        data: {sortable_handle: true}
      )
    end

    def toggle_button(question, body_id)
      content_tag(
        :button,
        question.question.presence || ::Event::Question.model_name.human,
        type: "button",
        class: "accordion-button py-2",
        data: {bs_toggle: "collapse", bs_target: "##{body_id}"}
      )
    end

    def position_field(fields)
      fields.hidden_field(:position, data: {sortable_target: "position"})
    end

    def new_question(admin:)
      object.class.reflect_on_association(assoc)&.klass&.new(admin:)
    end
  end
end
