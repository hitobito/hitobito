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

    it "renders nothing if field is profile only and present in profile" do
      expect(contact_data_field(:first_name)).to be_nil
    end

    it "marks required field as required if blank in profile" do
      person.update_columns(first_name: nil)

      expect(contact_data_field(:first_name)).to have_css("label.required")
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

  describe "#locked_contact_data_fields" do
    subject(:html) { helper.locked_contact_data_fields(form, event:) }

    it "renders profile only attrs present in profile as text" do
      expect(html).not_to have_css("fieldset")
      expect(html).to have_css("dd", text: "Top")
      expect(html).to have_text("Leader")
      expect(html).to have_text(person.email)
      expect(html).not_to have_field("entry_first_name")
    end

    it "renders hint above the values" do
      hint = "Diese Angaben können nur auf der Profilseite geändert werden."

      expect(html).to have_css(".form-text", text: hint, count: 1)
      expect(html.index(hint)).to be < html.index("Vorname")
    end

    it "separates locked values from form fields" do
      expect(html).to have_css("dl + hr")
    end

    it "renders no hint if hint text is blank" do
      allow(helper).to receive(:t).and_call_original
      allow(helper).to receive(:t).with("event.participation_contact_datas.profile_only_info")
        .and_return("")

      expect(html).to have_css("dd", text: "Top")
      expect(html).not_to have_css(".form-text")
    end

    it "renders profile only attrs in configured order" do
      expect(html.index("Vorname")).to be < html.index("Nachname")
      expect(html.index("Nachname")).to be < html.index("Haupt-E-Mail")
    end

    it "renders no form controls or labels" do
      expect(html).not_to have_css("input, label")
    end

    it "skips attrs blank in profile" do
      person.update_columns(birthday: nil)

      expect(html).not_to have_text("Geburtstag")
    end

    it "skips hidden attrs" do
      person.update_columns(birthday: Date.new(2000, 1, 1))
      event.update!(hidden_contact_attrs: ["birthday"])

      expect(html).not_to have_text("Geburtstag")
    end

    context "with wizard form builder" do
      let(:form) { WizardFormBuilder.new(:entry, entry, helper, {}) }

      it "aligns rows and hint with the wizard label column" do
        expect(html).to have_css("dt.col-md-3.col-lg-4", text: "Vorname")
        expect(html).to have_css(".form-text.offset-md-3.offset-lg-4")
      end
    end

    context "entry without profile only attrs" do
      let(:entry) { Event::Guest.new(first_name: "Top") }

      it "renders nothing" do
        expect(html).to be_nil
      end
    end
  end
end
