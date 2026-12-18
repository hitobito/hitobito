# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

module Event::ParticipationContactDatasHelper
  def contact_data_field(form, attr, event:, &field)
    return unless event.show_contact_attr?(attr)
    return if locked_by_profile?(form.object, attr)

    capture(&field)
  end

  def locked_contact_data_fields(form, event:)
    attrs = event.class.profile_only_contact_attrs.select do |attr|
      event.show_contact_attr?(attr) && locked_by_profile?(form.object, attr)
    end
    return if attrs.empty?

    rows = attrs.map { |attr| locked_contact_data_row(form, attr) }
    safe_join([profile_only_hint(form), content_tag(:dl, safe_join(rows), class: "mb-0"),
      tag.hr(class: "my-3")])
  end

  private

  def locked_contact_data_row(form, attr)
    content_tag(:div, class: "row mb-1") do
      content_tag(:dt, form.object.class.human_attribute_name(attr),
        class: "#{form.class.label_class} text-md-end fw-normal text-muted") +
        content_tag(:dd, format_attr(form.object.person, attr), class: "col mb-0")
    end
  end

  def profile_only_hint(form)
    hint = t("event.participation_contact_datas.profile_only_info")
    return if hint.blank?

    content_tag(:div, class: "row mb-2") do
      content_tag(:div, hint, class: "#{form.class.offset_class} col form-text mt-0")
    end
  end

  def locked_by_profile?(entry, attr)
    entry.try(:profile_only?, attr) && entry.present_in_profile?(attr)
  end
end
