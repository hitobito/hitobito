#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe PhoneNumber do
  context ".valid" do
    it "number must be present" do
      a1 = Fabricate.build(:phone_number, label: "privat", number: nil)
      expect(a1.valid?).to eq(false)
    end

    it "accepts swiss local number" do
      a1 = Fabricate.build(:phone_number, number: "0441234567")
      expect(a1.valid?).to eq(true)
    end

    it "accepts swiss number with +41 prefix" do
      a1 = Fabricate.build(:phone_number, number: "+41441234567")
      expect(a1.valid?).to eq(true)
    end

    it "rejects an invalid number" do
      a1 = Fabricate.build(:phone_number, number: "044123456")
      expect(a1.valid?).to eq(false)
    end

    it "formats the valid number" do
      a1 = Fabricate.build(:phone_number, number: "0441234567")
      expect(a1.valid?).to eq(true)
      expect(a1.number).to eq("+41 44 123 45 67")
    end
  end

  context "category scopes" do
    let(:person) { people(:top_leader) }
    let!(:mobile) do
      Fabricate(:phone_number, contactable: person,
        category: contact_account_categories(:phone_number_person_mobile))
    end
    let!(:landline) do
      Fabricate(:phone_number, contactable: person,
        category: contact_account_categories(:phone_number_person_landline))
    end
    let!(:work) do
      Fabricate(:phone_number, contactable: person,
        category: contact_account_categories(:phone_number_person_work))
    end

    it ".home finds numbers by home_category_keys" do
      expect(person.phone_numbers.home).to eq [landline]
    end

    it ".mobile finds numbers by mobile_category_keys" do
      expect(person.phone_numbers.mobile).to eq [mobile]
    end

    it ".home follows a configured home_category_keys" do
      allow(PhoneNumber).to receive(:home_category_keys).and_return(%w[landline work])

      expect(person.phone_numbers.home).to match_array [landline, work]
    end

    it "#home? and #mobile? match the same categories as the scopes" do
      expect([mobile, landline, work].map { |n| [n.home?, n.mobile?] })
        .to eq [[false, true], [true, false], [false, false]]
    end

    it ".mobile_category_for finds the first listed category of mobile_category_keys" do
      allow(PhoneNumber).to receive(:mobile_category_keys).and_return(%w[work mobile])

      expect(PhoneNumber.mobile_category_for(Person))
        .to eq contact_account_categories(:phone_number_person_mobile)
      expect(PhoneNumber.mobile_category_for(Group))
        .to eq contact_account_categories(:phone_number_group_mobile)
    end

    it "#home? follows a configured home_category_keys" do
      allow(PhoneNumber).to receive(:home_category_keys).and_return(%w[landline work])

      expect(work).to be_home
    end
  end

  context "paper trails", versioning: true do
    let(:person) { people(:top_leader) }
    let(:category) { contact_account_categories(:phone_number_person_other) }

    it "sets main on create" do
      expect do
        person.phone_numbers.create!(label: "Foo", number: "+41 44 123 45 67", category:)
      end.to change { PaperTrail::Version.count }.by(1)

      version = PaperTrail::Version.order(:created_at, :id).last
      expect(version.event).to eq("create")
      expect(version.main).to eq(person)
    end

    it "sets main on update" do
      account = person.phone_numbers.create(label: "Foo", number: "+41 44 123 45 67", category:)
      expect do
        account.update!(number: "021 987 65 43")
      end.to change { PaperTrail::Version.count }.by(1)

      version = PaperTrail::Version.order(:created_at, :id).last
      expect(version.event).to eq("update")
      expect(version.main).to eq(person)
    end

    it "sets main on destroy" do
      account = person.phone_numbers.create(label: "Foo", number: "+41 44 123 45 67", category:)
      expect do
        account.destroy!
      end.to change { PaperTrail::Version.count }.by(1)

      version = PaperTrail::Version.order(:created_at, :id).last
      expect(version.event).to eq("destroy")
      expect(version.main).to eq(person)
    end
  end
end
