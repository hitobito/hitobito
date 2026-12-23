#  Copyright (c) 2012-2017, Pfadibewegung Schweiz. This file is part of
#  hitobito_youth and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito_youth.

require "spec_helper"

describe Event::ParticipationContactData do
  let(:event) { events(:top_event) }
  let(:person) { people(:top_leader) }

  let(:attributes) do
    h = ActiveSupport::HashWithIndifferentAccess.new
    h.merge({email: "top_leader@example.com", nickname: ""})
  end

  context "validations" do
    it "validates contact attributes" do
      contact_data = participation_contact_data(attributes)
      event.update!(required_contact_attrs: ["nickname"])

      expect(contact_data).to be_invalid
      expect(contact_data.errors.full_messages.first).to eq("Übername muss ausgefüllt werden")
    end

    it "validates person attributes" do
      attrs = attributes
      attrs[:birthday] = "invalid"
      contact_data = participation_contact_data(attrs)

      expect(contact_data).to be_invalid
      expect(contact_data.errors.full_messages.first).to eq("Geburtstag ist kein gültiges Datum")
    end

    it "can have a mandatory phone-number" do
      contact_data = participation_contact_data(attributes)
      event.update!(required_contact_attrs: ["phone_numbers"])

      expect(contact_data).to be_invalid
      expect(contact_data.errors.full_messages.first).to eq("Telefonnummern muss ausgefüllt werden")
    end

    it "can handle deletion and mutation of phone-number" do
      event.update!(required_contact_attrs: ["phone_numbers"])
      mobile = contact_account_categories(:phone_number_person_mobile)
      existing_number = person.phone_numbers.create(number: "044 112 00 00", category: mobile, public: true)
      expect(person.phone_numbers.count).to be > 0

      add_a_number = {"number" => "044 110 00 00", "category_id" => mobile.id, "public" => "1",
                      "_destroy" => "false"}
      destroy_a_number = {"number" => "044 112 00 00", "category_id" => mobile.id, "public" => "1",
                          "_destroy" => "1", "id" => existing_number.id}

      contact_data = participation_contact_data(attributes.merge(phone_numbers_attributes: {0 => destroy_a_number}))
      expect(contact_data).to be_invalid

      contact_data = participation_contact_data(attributes.merge(phone_numbers_attributes: {0 => add_a_number,
                                                                                            1 => destroy_a_number}))
      expect(contact_data).to be_valid

      landline = contact_account_categories(:phone_number_person_landline)
      add_a_different_number = add_a_number.merge("category_id" => landline.id)
      contact_data = participation_contact_data(
        attributes.merge(phone_numbers_attributes: {0 => add_a_different_number})
      )
      expect(contact_data).to be_valid
    end
  end

  context "required marks" do
    it "ignores required marks of the person" do
      person.define_singleton_method(:mark_as_required?) { |_attr| true }

      expect(participation_contact_data(attributes).mark_as_required?(:birthday)).to be_falsey
    end
  end

  context "#required_attrs" do
    it "excludes profile only attrs present in profile" do
      expect(participation_contact_data(attributes).required_attrs).not_to include(:first_name)
    end

    it "includes profile only attrs blank in profile" do
      person.update_columns(first_name: nil)

      expect(participation_contact_data(attributes).required_attrs).to include(:first_name)
    end
  end

  context "profile only validation" do
    it "is invalid when changing profile only attr present in profile" do
      contact_data = participation_contact_data(attributes.merge(last_name: "Whoops, I don't know how the form works"))

      expect(contact_data).to be_invalid
    end

    it "is valid when profile only attr is blank in profile" do
      person.update_columns(birthday: nil)
      contact_data = participation_contact_data(attributes.merge(birthday: "1.1.2000"))

      expect(contact_data).to be_valid
    end

    it "is valid when attr is not profile only" do
      person.update_columns(nickname: "Actually I do have a nickname")
      contact_data = participation_contact_data(attributes.merge(nickname: "I want a different nickname"))

      expect(contact_data).to be_valid
    end
  end

  context "update person data" do
    it "updates person attributes" do
      contact_data = participation_contact_data(attributes.merge(nickname: "Foo"))

      contact_data.save

      person.reload

      expect(person.nickname).to eq("Foo")
    end

    it "updates person language" do
      person.language = "en"
      person.save(validate: false) # there's only german in core

      person.reload

      expect(person.language).to eq("en")

      contact_data = participation_contact_data(attributes.merge({language: "de"}))

      contact_data.save

      person.reload

      expect(person.language).to eq("de")
    end
  end

  private

  def participation_contact_data(attributes)
    Event::ParticipationContactData.new(event, person, attributes)
  end
end
