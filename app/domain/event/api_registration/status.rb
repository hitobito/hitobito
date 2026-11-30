# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# The status of a participation as reported via API. An unsaved participation reports
# the status it would get when saved, including a place the event would assign directly.
class Event::ApiRegistration::Status
  VALUES = %w[participant waiting_list pending].freeze

  def initialize(participation)
    @participation = participation
  end

  def to_s
    if @participation.active? || place_assigned_directly?
      "participant"
    elsif @participation.waiting_list?
      "waiting_list"
    else
      "pending"
    end
  end

  private

  def place_assigned_directly?
    @participation.new_record? && Event::ParticipantAssigner.new(@participation).assign_directly?
  end
end
