# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Event::ParticipationContactDatasHelper, type: :helper do
  let(:event) { events(:top_event) }
  let(:person) { people(:top_leader) }
  let(:entry) { Event::ParticipationContactData.new(event, person, {}) }
  let(:form) { StandardFormBuilder.new(:entry, entry, helper, {}) }

  def contact_data_field(attr)
    helper.contact_data_field(form, attr, event:) { form.labeled_string_field(attr) }
  end

  describe "#contact_data_field" do
    it "renders field if attr is not profile only" do
      expect(contact_data_field(:town)).to have_field("entry_town")
    end

    it "renders field if attr is profile only but nil" do
      person.update_columns(birthday: nil)

      expect(contact_data_field(:birthday)).to have_field("entry_birthday")
    end

    it "renders text label and hint if field is profile only" do
      html = contact_data_field(:first_name)

      expect(html).to have_text("Top")
      expect(html)
        .to have_text("Dieser Wert kann während einer Anmeldung nicht angepasst werden.")
    end

    it "renders nothing if attr is hidden" do
      event.update!(hidden_contact_attrs: ["town"])

      expect(contact_data_field(:town)).to be_nil
    end

    context "entry without profile only attrs" do
      let(:entry) { Event::Guest.new(first_name: "Top") }

      it "renders field" do
        expect(contact_data_field(:first_name)).to have_field("entry_first_name")
      end
    end
  end
end
