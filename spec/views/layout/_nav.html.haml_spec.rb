# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe "layouts/_nav.html.haml" do
  subject { Capybara::Node::Simple.new(raw(rendered)) }

  let(:person) { people(:top_leader) }

  before do
    allow(controller).to receive(:current_user).and_return(person)
    allow(view).to receive(:current_user).and_return(person)
    allow(view).to receive(:current_person).and_return(person)
    allow(view).to receive(:person_home_path).and_return("")
    allow(view).to receive(:url_for).and_return("")
  end

  it "shows job observations link" do
    render
    expect(subject).to have_link("Exporte und Aufgaben")
  end

  it "does not show job observations link without index permission" do
    allow(view).to receive(:can?).and_call_original
    allow(view).to receive(:can?).with(:index, JobObservation).and_return(false)

    render
    expect(subject).to have_no_link("Exporte und Aufgaben")
  end
end
