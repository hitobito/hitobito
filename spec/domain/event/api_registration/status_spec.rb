# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Event::ApiRegistration::Status do
  let(:course) { events(:top_course) }

  before { course.update_columns(automatic_assignment: false, maximum_participants: nil) }

  def status_of(participation) = described_class.new(participation).to_s

  def application(**attrs)
    Fabricate(:event_participation, event: course, active: false,
      application: Fabricate(:event_application, priority_1: course, **attrs))
  end

  def unsaved_application
    Event::Participation.new(event: course, participant: Fabricate(:person)).tap do |participation|
      participation.roles.build(type: course.class.participant_types.first.sti_name)
      participation.init_application
    end
  end

  it "reports active participations as participant" do
    expect(status_of(Fabricate(:event_participation, event: course, active: true)))
      .to eq "participant"
  end

  it "reports applications on the waiting list" do
    expect(status_of(application(waiting_list: true))).to eq "waiting_list"
  end

  it "reports other applications as pending" do
    expect(status_of(application)).to eq "pending"
  end

  it "reports saved applications as pending even if a place could be assigned directly" do
    course.update_columns(automatic_assignment: true)
    expect(status_of(application)).to eq "pending"
  end

  context "for an unsaved application" do
    it "reports a place the event would assign directly" do
      course.update_columns(automatic_assignment: true)
      expect(status_of(unsaved_application)).to eq "participant"
    end

    it "reports pending if the place needs approval" do
      expect(status_of(unsaved_application)).to eq "pending"
    end

    it "reports the waiting list of a full event" do
      course.update_columns(waiting_list: true, maximum_participants: 1, participant_count: 1)
      expect(status_of(unsaved_application)).to eq "waiting_list"
    end
  end
end
