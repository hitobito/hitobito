#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe "people/_attrs.html.haml" do
  subject(:dom) do
    render
    Capybara.string(rendered)
  end

  let(:person) { people(:bottom_member) }
  let(:current_user) { people(:top_leader) }

  before do
    assign(:group, groups(:bottom_layer_one))
    assign(:qualifications, [])
    assign(:tags, [])
    Fabricate(:phone_number, contactable: person, number: "+41 77 123 45 67", public: false)
    allow(view).to receive_messages(
      parent: groups(:top_group),
      entry: PersonDecorator.decorate(person),
      current_user:
    )
    allow(controller).to receive(:current_user).and_return(current_user)
    allow(view).to receive(:can?).and_call_original
    allow(view).to receive(:cannot?).and_call_original
  end

  context "show full" do
    before do
      allow(view).to receive(:can?).with(:show_full, anything).and_return(true)
      allow(view).to receive(:can?).with(:show_details, anything).and_return(true)
      allow(view).to receive(:cannot?).with(:show_details, anything).and_return(false)
    end

    it "shows roles" do
      is_expected.to have_content "Aktive Rollen"
    end

    it "shows private contact data" do
      is_expected.to have_content "+41 77 123 45 67"
    end

    it "shows person number" do
      is_expected.to have_css("dt", text: "Personennummer")
      is_expected.to have_css("dd", text: person.id.to_s)
    end
  end

  context "show details" do
    before do
      allow(view).to receive(:can?).with(:show_full, anything).and_return(false)
      allow(view).to receive(:can?).with(:show_details, anything).and_return(true)
      allow(view).to receive(:cannot?).with(:show_details, anything).and_return(false)
    end

    it "does not show roles" do
      is_expected.not_to have_content "Aktive Rollen"
    end

    it "shows private contact data" do
      is_expected.to have_content "+41 77 123 45 67"
    end

    it "shows person number" do
      is_expected.to have_css("dt", text: "Personennummer")
      is_expected.to have_css("dd", text: person.id.to_s)
    end
  end

  context "without show full or show details" do
    before do
      allow(view).to receive(:can?).with(:show_full, anything).and_return(false)
      allow(view).to receive(:can?).with(:show_details, anything).and_return(false)
      allow(view).to receive(:cannot?).with(:show_details, anything).and_return(true)
    end

    it "does not show roles" do
      is_expected.not_to have_content "Aktive Rollen"
    end

    it "does not show private contact data" do
      is_expected.not_to have_content "+41 77 123 45 67"
    end

    it "does not show person number" do
      is_expected.not_to have_css("dt", text: "Personennummer")
    end
  end

  describe "upcoming participations" do
    before { travel_to "2012-01-01" }

    it "shows each participation by event type" do
      Fabricate(:event_participation, event: events(:top_event), participant: person, active: true)

      courses_section = dom.find("section", text: "Meine nächsten Kurse")
      events_section = dom.find("section", text: "Meine nächsten Anlässe")

      expect(courses_section).to have_text "Top Course"
      expect(courses_section).not_to have_text "Top Event"
      expect(events_section).to have_text "Top Event"
      expect(events_section).not_to have_text "Top Course"
    end

    context "people managers enabled" do
      let(:managed) do
        Fabricate(:person, first_name: "Kevin").tap { |managed| PeopleManager.create!(manager: person, managed:) }
      end

      before do
        allow_any_instance_of(FeatureGate).to receive(:enabled?).and_call_original
        allow_any_instance_of(FeatureGate).to receive(:enabled?)
          .with("people.people_managers").and_return(true)
      end

      it "shows participations of manageds" do
        Fabricate(
          :event_participation,
          event: events(:top_event),
          participant: managed,
          active: true
        )

        section = dom.find("section", text: "Nächste Anlässe der Kinder")
        expect(section).to have_content "Top Event"
        expect(section).to have_content "Kevin"
      end
    end
  end
end
