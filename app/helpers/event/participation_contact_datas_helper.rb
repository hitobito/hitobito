# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

module Event::ParticipationContactDatasHelper
  def contact_data_field(form, attr, event:, &field)
    return unless event.show_contact_attr?(attr)
    return if form.object.try(:locked_by_profile?, attr)

    capture(&field)
  end

  def locked_contact_attrs(form, event:)
    event.class.profile_only_contact_attrs.select do |attr|
      event.show_contact_attr?(attr) && form.object.try(:locked_by_profile?, attr)
    end
  end
end
