# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Event::ApiRegistration::Status do
  let(:course) { events(:top_course) }

  def status_of(participation) = described_class.new(participation).to_s

  def application(**attrs)
    Fabricate(:event_participation, event: course, active: false,
      application: Fabricate(:event_application, priority_1: course, **attrs))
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
end
