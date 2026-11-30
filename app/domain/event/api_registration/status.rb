# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# The status of a participation as reported via API.
class Event::ApiRegistration::Status
  VALUES = %w[participant waiting_list pending].freeze

  def initialize(participation)
    @participation = participation
  end

  def to_s
    if @participation.active?
      "participant"
    elsif @participation.waiting_list?
      "waiting_list"
    else
      "pending"
    end
  end
end
