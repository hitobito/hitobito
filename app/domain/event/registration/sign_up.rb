# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class Event::Registration::SignUp
  attr_reader :participation

  def self.build_participation(event, role_type, **participant)
    event.participations.new(participant).tap do |participation|
      role = participation.roles.build(type: role_type)
      role.participation = participation
    end
  end

  def initialize(participation)
    @participation = participation
  end

  # Applications are confirmed by assigning a place.
  def active_by_default?
    !participation.applying_participant?
  end

  def assigner
    @assigner ||= Event::ParticipantAssigner.new(participation)
  end

  # Returns whether a place was assigned, including its confirmation.
  def assign_place(wanted = assigner.assign_directly?)
    assigner.assign_directly(wanted)
  end

  def enqueue_confirmation
    Event::ParticipationConfirmationJob.new(participation).enqueue!
  end

  def enqueue_notification
    Event::ParticipationNotificationJob.new(participation).enqueue!
  end
end
