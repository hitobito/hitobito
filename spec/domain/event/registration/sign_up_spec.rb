# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Event::Registration::SignUp do
  let(:person) { Fabricate(:person) }
  let(:pending_jobs) { Delayed::Job.where(locked_at: nil, failed_at: nil).map(&:payload_object) }

  def build_participation(event)
    described_class.build_participation(event, event.participant_types.first.sti_name,
      participant: person)
  end

  describe ".build_participation" do
    it "builds a participation of the person with the given role in the event" do
      event = events(:top_event)
      participation = build_participation(event)

      expect(participation.event).to eq event
      expect(participation.participant).to eq person
      expect(participation.roles.map(&:class)).to eq [Event::Role::Participant]
      expect(participation.roles.first.participation).to eq participation
    end
  end

  describe "#active_by_default?" do
    it "is true for events without applications" do
      sign_up = described_class.new(build_participation(events(:top_event)))
      expect(sign_up).to be_active_by_default
    end

    it "is false for applications to courses" do
      sign_up = described_class.new(build_participation(events(:top_course)))
      expect(sign_up).not_to be_active_by_default
    end
  end

  describe "#assign_place" do
    let(:course) { events(:top_course) }
    let(:participation) { build_participation(course).tap(&:init_application) }
    let(:sign_up) { described_class.new(participation) }

    before do
      course.update_columns(automatic_assignment: false, maximum_participants: nil)
      participation.save!
    end

    it "assigns a place with automatic assignment" do
      course.update_columns(automatic_assignment: true)

      expect(sign_up.assign_place).to be true
      expect(participation.reload).to be_active
    end

    it "assigns no place without automatic assignment" do
      expect(sign_up.assign_place).to be false
      expect(participation.reload).not_to be_active
    end

    it "assigns a place if wanted" do
      expect(sign_up.assign_place(true)).to be true
      expect(participation.reload).to be_active
    end
  end

  describe "jobs" do
    let(:participation) { Fabricate(:event_participation, event: events(:top_event)) }
    let(:sign_up) { described_class.new(participation) }

    it "enqueues the confirmation" do
      sign_up.enqueue_confirmation
      expect(pending_jobs).to include instance_of(Event::ParticipationConfirmationJob)
    end

    it "enqueues the notification" do
      sign_up.enqueue_notification
      expect(pending_jobs).to include instance_of(Event::ParticipationNotificationJob)
    end
  end
end
