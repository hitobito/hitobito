# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

module Event::ParticipationContactDatasHelper
  def contact_data_field(form, attr, event:, &field)
    return unless event.show_contact_attr?(attr)
    return capture(&field) unless locked_by_profile?(form.object, attr)

    value = format_attr(form.object.person, attr)
    hint = t("event.participation_contact_datas.profile_only_info")

    form.labeled(attr) do
      content_tag(:p, value, class: "form-control-plaintext pb-0") +
        content_tag(:div, hint, class: "form-text mt-0")
    end
  end

  private

  def locked_by_profile?(entry, attr)
    entry.try(:profile_only?, attr) && entry.present_in_profile?(attr)
  end
end
