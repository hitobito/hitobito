# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Event::ApiRegistration::Applicant do
  let(:event) { events(:top_event) }
  let(:values) { {first_name: "Anna", last_name: "Muster", email: "anna@example.com"} }
  let(:privacy_policy_accepted) { false }

  subject(:applicant) { described_class.new(event, values, privacy_policy_accepted:) }

  def validate
    applicant.validate
    applicant.errors
  end

  def attach_privacy_policy
    file = Rails.root.join("spec", "fixtures", "files", "images", "logo.png")
    policy = ActiveStorage::Blob.create_and_upload!(io: File.open(file, "rb"),
      filename: "logo.png", content_type: "image/png").signed_id
    groups(:top_layer).update!(privacy_policy: policy)
  end

  describe "#validate" do
    it "accepts first name, last name and email" do
      expect(validate).to be_empty
    end

    it "requires the mandatory contact attributes" do
      values.replace(nickname: "Anni")
      expect(validate.details.transform_values { |d| d.pluck(:error) })
        .to include(first_name: [:blank], last_name: [:blank], email: [:blank])
    end

    it "does not repeat a missing name on base" do
      values.replace(email: "anna@example.com")
      expect(validate.details).not_to have_key(:base)
    end

    it "requires the contact attributes required by the event" do
      event.update!(required_contact_attrs: %w[town phone_numbers])
      expect(validate.of_kind?(:town, :blank)).to be true
      expect(validate.of_kind?(:phone_numbers, :blank)).to be true
    end

    it "rejects invalid email addresses once" do
      values[:email] = "anna-at-example"
      expect(validate.details[:email].pluck(:error)).to eq [:invalid]
    end

    it "rejects email addresses failing hitobito's email check" do
      allow(Truemail).to receive(:valid?).and_return(false)
      values[:email] = "anna@unknown-domain.ch"
      expect(validate.details[:email].pluck(:error)).to eq [:invalid]
    end

    it "does not reveal that a person with the email exists" do
      values[:email] = people(:top_leader).email.upcase
      expect(validate).to be_empty
    end

    it "reports invalid person attributes" do
      values[:gender] = "x"
      expect(validate).to include(:gender)
    end

    it "reports invalid phone numbers on phone_numbers" do
      values[:phone_numbers] = [{number: "not a number"}]
      expect(validate.attribute_names).to eq [:phone_numbers]
    end

    it "accepts a single phone number" do
      values[:phone_numbers] = [{"number" => "079 123 45 67"}]
      expect(validate).to be_empty
    end

    it "rejects more than one phone number" do
      values[:phone_numbers] = [{number: "079 123 45 67"}, {number: "031 123 45 67"}]
      expect(validate.details[:phone_numbers]).to eq [{error: :only_one}]
    end

    it "rejects phone numbers given otherwise than as objects with a number" do
      ["079 123 45 67", ["079 123 45 67"], [{number: "079 123 45 67", category: "landline"}],
        [{}], [{number: 41_791_234_567}]].each do |phone_numbers|
        values[:phone_numbers] = phone_numbers
        applicant = described_class.new(event, values)
        applicant.validate
        expect(applicant.errors.details[:phone_numbers]).to eq([{error: :invalid}]),
          phone_numbers.inspect
      end
    end

    context "with privacy policy" do
      before { attach_privacy_policy }

      it "requires its acceptance" do
        expect(validate.of_kind?(:privacy_policy_accepted, :accepted)).to be true
      end

      context "accepted" do
        let(:privacy_policy_accepted) { true }

        it "is valid" do
          expect(validate).to be_empty
        end
      end

      context "of an existing person who has accepted before" do
        before do
          people(:top_leader).update!(privacy_policy_accepted: true)
          values[:email] = people(:top_leader).email
        end

        it "requires its acceptance again, not to reveal the person" do
          expect(validate.of_kind?(:privacy_policy_accepted, :accepted)).to be true
        end
      end
    end
  end

  describe "#values" do
    it "include attributes added by wagons" do
      allow(Event).to receive(:possible_contact_attrs)
        .and_return(Event.possible_contact_attrs + [:additional_information])
      values[:additional_information] = "Firma AG"

      expect(applicant.values).to include(additional_information: "Firma AG")
      expect(applicant.person.additional_information).to eq "Firma AG"
    end

    it "ignores contact attributes hidden by the event" do
      event.update!(hidden_contact_attrs: %w[nickname])
      values[:nickname] = "Anni"
      expect(applicant.values).not_to have_key(:nickname)
      expect(validate).to be_empty
    end

    it "ignores the phone number if the event hides phone numbers" do
      event.update!(hidden_contact_attrs: %w[phone_numbers])
      values[:phone_numbers] = [{number: "079 123 45 67"}]
      expect(applicant.values).not_to have_key(:phone_numbers)
      expect(applicant.person.phone_numbers).to be_empty
    end
  end

  describe "#person" do
    it "finds an existing person by email ignoring case" do
      values[:email] = people(:top_leader).email.upcase
      expect(applicant.person).to eq people(:top_leader)
      expect(applicant).not_to be_new_person
    end

    it "builds a new person without password, roles or privacy acceptance" do
      person = applicant.person
      expect(applicant).to be_new_person
      expect(person).to be_new_record
      expect(person.attributes.symbolize_keys).to include(first_name: "Anna", last_name: "Muster",
        email: "anna@example.com", encrypted_password: nil)
      expect(person.roles).to be_empty
      expect(person.privacy_policy_accepted_at).to be_nil
    end

    it "uses the submitted language" do
      values[:language] = "it"
      expect(I18n.with_locale(:fr) { applicant.person.language }).to eq "it"
    end

    it "uses the request locale without submitted language" do
      expect(I18n.with_locale(:fr) { applicant.person.language }).to eq "fr"
    end

    it "adds the phone number as mobile number" do
      values[:phone_numbers] = [{number: "079 123 45 67"}]
      phone = applicant.person.phone_numbers.first
      expect(phone.number).to eq "079 123 45 67"
      expect(phone.category).to eq Event::Guest.phone_number_category
    end
  end

  describe "#save" do
    let(:privacy_policy_accepted) { true }

    context "for a new person" do
      it "stores the acceptance of the privacy policy" do
        attach_privacy_policy
        expect(applicant.save).to be true
        expect(applicant.person.reload.privacy_policy_accepted_at).to be_present
      end

      it "stores no acceptance without a privacy policy to accept" do
        expect(applicant.save).to be true
        expect(applicant.person.reload.privacy_policy_accepted_at).to be_nil
      end

      it "reports the errors of the person" do
        allow(applicant.person).to receive(:save) do
          applicant.person.errors.add(:town, :invalid)
          false
        end
        expect(applicant.save).to be false
        expect(applicant.errors.details).to eq(town: [{error: :invalid}])
      end

      it "reports errors of attributes the API does not take on base" do
        allow(applicant.person).to receive(:save) do
          applicant.person.errors.add(:household_key, :invalid)
          false
        end
        expect(applicant.save).to be false
        expect(applicant.errors.details).to eq(base: [{error: :invalid}])
      end

      context "with after_create callback of the sign-up" do
        let(:callback) { ->(creator) { creator.person.update!(nickname: "Neu") } }

        around do |example|
          Event::Registration::PersonCreator.after_create(callback)
          example.run
        ensure
          Event::Registration::PersonCreator.skip_callback(:create, :after, callback)
        end

        it "runs it like for a sign-up in the web" do
          expect(applicant.save).to be true
          expect(applicant.person.reload.nickname).to eq "Neu"
        end
      end
    end

    context "for an existing person" do
      let(:person) { people(:top_leader) }

      around do |example|
        described_class.updatable_attributes = [:town]
        example.run
      ensure
        described_class.updatable_attributes = []
      end

      it "overwrites only the submitted updatable attributes" do
        values.replace(email: person.email, town: "Thun", zip_code: "3600")
        expect(applicant.save).to be true
        expect(person.reload.town).to eq "Thun"
        expect(person.zip_code).not_to eq "3600"
      end

      it "keeps invalid stored data of the person if nothing changes" do
        person.update_column(:zip_code, "abc")
        values.replace(email: person.email, town: person.town)
        expect(applicant.save).to be true
      end

      it "does not save without changes" do
        values.replace(email: person.email, town: person.town)
        expect(applicant.person).not_to receive(:save)
        expect(applicant.save).to be true
      end

      it "overwrites nothing without updatable attributes" do
        described_class.updatable_attributes = []
        values.replace(email: person.email, town: "Thun")
        expect { applicant.save }.not_to change { person.reload.town }
      end

      it "never overwrites phone numbers" do
        described_class.updatable_attributes = [:town, :phone_numbers]
        values.replace(email: person.email, phone_numbers: [{number: "079 123 45 67"}])
        expect { applicant.save }.not_to change { person.phone_numbers.count }
      end

      it "reports the errors of the person" do
        values.replace(email: person.email, town: "Thun")
        allow(applicant.person).to receive(:save) do
          applicant.person.errors.add(:town, :invalid)
          false
        end
        expect(applicant.save).to be false
        expect(applicant.errors.details).to eq(town: [{error: :invalid}])
      end

      context "with privacy policy" do
        before { attach_privacy_policy }

        it "stores the acceptance" do
          values.replace(email: person.email)
          expect(applicant.save).to be true
          expect(person.reload.privacy_policy_accepted_at).to be_present
        end

        it "keeps an earlier acceptance" do
          person.update!(privacy_policy_accepted: true)
          values.replace(email: person.email)
          expect { applicant.save }.not_to change { person.reload.privacy_policy_accepted_at }
        end
      end
    end
  end
end
