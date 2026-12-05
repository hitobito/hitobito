# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Event::ContactRequirements do
  let(:event) { events(:top_event) }
  let(:person) { Person.new(first_name: "Anna", last_name: "Muster", email: "anna@example.com") }

  subject(:requirements) { described_class.new(event, person) }

  def error_details
    requirements.validate
    requirements.errors.details.transform_values { |details| details.pluck(:error) }
  end

  it "accepts the mandatory attributes" do
    expect(requirements).to be_valid
  end

  it "requires the mandatory attributes" do
    person.last_name = " "
    expect(error_details).to eq(last_name: [:blank])
  end

  it "requires the attributes required by the event" do
    event.update!(required_contact_attrs: %w[town birthday])
    person.town = "Bern"
    expect(error_details).to eq(birthday: [:blank])
  end

  it "takes false as given" do
    allow(event).to receive(:required_contact_attrs).and_return(%w[company])
    person.company = false
    expect(requirements).to be_valid
  end

  it "reports attributes the person does not have as missing" do
    requirements = described_class.new(event, person, required_attrs: [:removed_by_wagon])
    requirements.validate
    expect(requirements.errors.details).to eq(removed_by_wagon: [{error: :blank}])
    expect(requirements.errors.full_messages).to eq ["Removed by wagon muss ausgefüllt werden"]
  end

  it "takes lists of values like other values" do
    allow(person).to receive(:skills).and_return(%w[Jonglieren])
    requirements = described_class.new(event, person, required_attrs: [:skills])
    expect(requirements).to be_valid
  end

  it "takes the required attributes if given" do
    requirements = described_class.new(event, person, required_attrs: [:town])
    person.email = nil
    requirements.validate
    expect(requirements.errors.attribute_names).to eq [:town]
  end

  context "with required phone numbers" do
    before { event.update!(required_contact_attrs: %w[phone_numbers]) }

    it "requires a phone number" do
      expect(error_details).to eq(phone_numbers: [:blank])
    end

    it "accepts a phone number" do
      person.phone_numbers.build(number: "079 123 45 67")
      expect(requirements).to be_valid
    end

    it "requires a number" do
      person.phone_numbers.build(number: "")
      expect(error_details).to eq(phone_numbers: [:blank])
    end

    it "ignores phone numbers marked for destruction" do
      person = people(:top_leader)
      Fabricate(:phone_number, contactable: person)
      person.phone_numbers.each(&:mark_for_destruction)

      requirements = described_class.new(event, person)
      expect(requirements).not_to be_valid
    end
  end

  it "names attributes like people" do
    person.last_name = nil
    requirements.validate
    expect(requirements.errors.full_messages).to eq ["Nachname muss ausgefüllt werden"]
  end
end
