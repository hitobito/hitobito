# frozen_string_literal: true

#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Import::Person do
  context "keys" do
    subject { Import::Person.fields.pluck(:key) }

    it "contains social media" do
      is_expected.to include("social_account_facebook")
    end

    it "contains phone number" do
      is_expected.to include("phone_number_work")
    end

    it "contains additional email" do
      is_expected.to include("additional_email_work")
    end
  end

  context "labels" do
    subject { Import::Person.fields.pluck(:value) }

    it "contains social media" do
      is_expected.to include("Social Media Adresse Facebook")
    end

    it "contains phone number" do
      is_expected.to include("Telefonnummer Arbeit")
    end

    it "contains additional email" do
      is_expected.to include("Weitere E-Mail Arbeit")
    end
  end

  context "extract contact accounts" do
    let(:data) do
      {first_name: "foo",
       social_account_facebook: "foobar",
       phone_number_work: "0123",
       additional_email_work: "mutter@example.com"}
    end
    let(:person) { Person.new }

    before { Import::Person.new(person, data.with_indifferent_access).populate }

    subject { person }

    its(:first_name) { should eq "foo" }
    its("phone_numbers.first") { should be_present }
    its("phone_numbers.first.category") { should eq contact_account_categories(:phone_number_person_work) }
    its("phone_numbers.first.number") { should eq "0123" }

    its("social_accounts.first") { should be_present }
    its("social_accounts.first.category") { should eq contact_account_categories(:social_account_person_facebook) }
    its("social_accounts.first.name") { should eq "foobar" }

    its("additional_emails.first") { should be_present }
    its("additional_emails.first.category") { should eq contact_account_categories(:additional_email_person_work) }
    its("additional_emails.first.email") { should eq "mutter@example.com" }
  end

  context "tags" do
    let(:data) do
      {first_name: "foo",
       tags: "de, responsible:jack,foo bar"}
    end

    let(:person) { Fabricate(:person) }
    let(:import_person) do
      Import::Person.new(person, data.with_indifferent_access, can_manage_tags: can_manage_tags)
    end

    before do
      import_person.populate
    end

    subject { person }

    context "can manage" do
      let(:can_manage_tags) { true }

      its("tag_list") { should eq ["de", "responsible:jack", "foo bar"] }
      its("tags.count") { should eq 0 }

      it "saves the tags" do
        import_person.save
        expect(person.tags.count).to eq(3)
      end
    end

    context "cannot manage" do
      let(:can_manage_tags) { false }

      its("tag_list") { should eq [] }
    end
  end

  context "tags without permission to create them" do
    let(:person) { Fabricate(:person, tag_list: ["present"]) }
    let(:override) { false }
    let(:data) { {first_name: "foo", tags: "DE, responsible: jack, \"foo, bar\", new"} }
    let(:import_person) do
      Import::Person.new(person, data.with_indifferent_access,
        can_manage_tags: true, can_create_tags: false, override: override)
    end

    before do
      Fabricate(:tag, name: "de")
      Fabricate(:tag, name: "foo, bar")
      import_person.populate
    end

    it "assigns existing tags only" do
      expect(import_person.ignored_tags).to eq ["responsible:jack", "new"]

      import_person.save
      expect(person.reload.tag_list).to match_array ["present", "de", "foo, bar"]
      expect(ActsAsTaggableOn::Tag.named_any(["responsible:jack", "new"])).to be_empty
    end

    context "with override behaviour" do
      let(:override) { true }

      it "replaces tags with existing ones only" do
        import_person.save
        expect(person.reload.tag_list).to match_array ["de", "foo, bar"]
        expect(ActsAsTaggableOn::Tag.named_any(["responsible:jack", "new"])).to be_empty
      end
    end
  end

  context "with keep behaviour" do
    before do
      Import::Person.new(person, data.with_indifferent_access,
        override: false, can_manage_tags: true).populate
    end

    subject { person }

    context "default value" do
      let(:person) { Person.new }
      let(:data) { {language: "fr"} }

      its("language") { should eq "fr" }
    end

    context "keeps existing attributes" do
      let(:person) do
        Fabricate(:person, email: "foo@example.com", first_name: "Peter", last_name: "Muster")
      end

      let(:data) do
        {first_name: "foo",
         last_name: "",
         email: "foo@example.com",
         town: "Bern",
         birthday: "-"}
      end

      its("first_name") { should eq "Peter" }
      its("last_name") { should eq "Muster" }
      its("town") { should eq "Bern" }
      its("address") { should be_nil }
      its("birthday") { should be_nil }
    end

    context "keeps existing contact accounts" do
      let(:person) do
        p = Fabricate(:person, email: "foo@example.com")
        p.phone_numbers.create!(number: "+41 44 123 45 67",
          category: contact_account_categories(:phone_number_person_landline))
        p.phone_numbers.create!(number: "+41 77 456 78 90",
          category: contact_account_categories(:phone_number_person_mobile))
        p.social_accounts.create!(name: "foo", category: contact_account_categories(:social_account_person_facebook))
        p.social_accounts.create!(name: "foo", category: contact_account_categories(:social_account_person_x_twitter))
        p.additional_emails.create!(email: "foo@example.com",
          category: contact_account_categories(:additional_email_person_private))
        p.additional_emails.create!(email: "bar@example.com",
          category: contact_account_categories(:additional_email_person_work))
        p
      end

      let(:data) do
        {first_name: "foo",
         email: "foo@example.com",
         social_account_facebook: "foo",
         social_account_x_twitter: "bar",
         phone_number_mobile: "+41 77 789 01 23",
         additional_email_work: "bar@example.com",
         additional_email_invoices: "privat@example.com"}
      end

      its("phone_numbers.first.category") { should eq contact_account_categories(:phone_number_person_landline) }
      its("phone_numbers.first.number") { should eq "+41 44 123 45 67" }
      its("phone_numbers.second.category") { should eq contact_account_categories(:phone_number_person_mobile) }
      its("phone_numbers.second.number") { should eq "+41 77 456 78 90" }

      its("social_accounts.first.category") { should eq contact_account_categories(:social_account_person_facebook) }
      its("social_accounts.first.name") { should eq "foo" }
      its("social_accounts.second.category") { should eq contact_account_categories(:social_account_person_x_twitter) }
      its("social_accounts.second.name") { should eq "foo" }

      its("additional_emails.first.category") { should eq contact_account_categories(:additional_email_person_private) }
      its("additional_emails.first.email") { should eq "foo@example.com" }
      its("additional_emails.second.category") { should eq contact_account_categories(:additional_email_person_work) }
      its("additional_emails.second.email") { should eq "bar@example.com" }
      its("additional_emails.third.category") {
        should eq contact_account_categories(:additional_email_person_invoices)
      }
      its("additional_emails.third.email") { should eq "privat@example.com" }
    end

    context "keeps existing tags" do
      let(:person) do
        p = Fabricate(:person, email: "foo@example.com")
        p.tag_list.add("foo bar", "bar")
        p.save!
        p
      end

      context "nonempty" do
        let(:data) do
          {first_name: "foo",
           tags: "de, responsible:jack,foo bar"}
        end

        its("tag_list") { should eq ["foo bar", "bar", "de", "responsible:jack"] }
      end

      context "empty" do
        let(:data) do
          {first_name: "foo"}
        end

        its("tag_list") { should eq ["foo bar", "bar"] }
      end
    end
  end

  context "with override behaviour" do
    before do
      Import::Person.new(person, data.with_indifferent_access,
        override: true, can_manage_tags: true).populate
    end

    subject { person }

    context "overrides existing attributes" do
      let(:person) do
        Fabricate(:person,
          email: "foo@example.com",
          first_name: "Peter",
          last_name: "Muster",
          street: "EP",
          housenumber: "4")
      end

      let(:data) do
        {first_name: "foo",
         last_name: "",
         email: "foo@example.com",
         town: "Bern"}
      end

      its("first_name") { should eq "foo" }
      its("last_name") { should eq "" }
      its("town") { should eq "Bern" }
      its("street") { should eq "EP" }
      its("housenumber") { should eq "4" }
    end

    context "overrides existing contact accounts" do
      let(:person) do
        p = Fabricate(:person, email: "foo@example.com")
        p.phone_numbers.create!(number: "+41 44 123 45 67",
          category: contact_account_categories(:phone_number_person_landline))
        p.phone_numbers.create!(number: "+41 77 456 78 90",
          category: contact_account_categories(:phone_number_person_mobile))
        p.social_accounts.create!(name: "foo", category: contact_account_categories(:social_account_person_facebook))
        p.social_accounts.create!(name: "foo", category: contact_account_categories(:social_account_person_x_twitter))
        p.additional_emails.create!(email: "foo@example.com",
          category: contact_account_categories(:additional_email_person_private))
        p.additional_emails.create!(email: "bar@example.com",
          category: contact_account_categories(:additional_email_person_work))
        p
      end

      let(:data) do
        {first_name: "foo",
         email: "foo@example.com",
         social_account_facebook: "foo",
         social_account_x_twitter: "bar",
         phone_number_mobile: "+41 77 789 01 23",
         additional_email_work: "bar@example.com",
         additional_email_invoices: "privat@example.com"}
      end

      its("phone_numbers.first.category") { should eq contact_account_categories(:phone_number_person_landline) }
      its("phone_numbers.first.number") { should eq "+41 44 123 45 67" }
      its("phone_numbers.second.category") { should eq contact_account_categories(:phone_number_person_mobile) }
      its("phone_numbers.second.number") { should eq "+41 77 789 01 23" }

      its("social_accounts.first.category") { should eq contact_account_categories(:social_account_person_facebook) }
      its("social_accounts.first.name") { should eq "foo" }
      its("social_accounts.second.category") { should eq contact_account_categories(:social_account_person_x_twitter) }
      its("social_accounts.second.name") { should eq "bar" }

      its("additional_emails.first.category") { should eq contact_account_categories(:additional_email_person_private) }
      its("additional_emails.first.email") { should eq "foo@example.com" }
      its("additional_emails.second.category") { should eq contact_account_categories(:additional_email_person_work) }
      its("additional_emails.second.email") { should eq "bar@example.com" }
      its("additional_emails.third.category") {
        should eq contact_account_categories(:additional_email_person_invoices)
      }
      its("additional_emails.third.email") { should eq "privat@example.com" }
    end

    context "overrides existing tags" do
      let(:person) do
        p = Fabricate(:person, email: "foo@example.com")
        p.tag_list.add("foo bar", "bar")
        p.save!
        p
      end

      context "nonempty" do
        let(:data) do
          {first_name: "foo",
           tags: "de, responsible:jack,foo bar"}
        end

        its("tag_list") { should eq ["de", "responsible:jack", "foo bar"] }
      end

      context "empty" do
        let(:data) do
          {first_name: "foo"}
        end

        its("tag_list") { should eq [] }
      end
    end
  end

  context "can assign mass assigned attributes" do
    let(:person) { Fabricate(:person) }

    it "all protected attributes are filtered via blacklist" do
      public_attributes = person.attributes.reject do |key, _value|
        Person::INTERNAL_ATTRS.include?(key.to_sym)
      end
      expect(public_attributes.size).to eq 21 # lists tag_list
      expect do
        Import::Person.new(person, public_attributes).populate
      end.not_to raise_error
    end
  end

  context "tracks emails" do
    let(:emails) { ["foo@bar.com", "", nil, "bar@foo.com", "foo@bar.com"] }

    let(:import_people) do
      emails_tracker = {}
      emails.map do |email|
        person_attrs = Fabricate.build(:person, email: email).attributes.select do |attr|
          attr =~ /name|email/
        end
        import_person = Import::Person.new(Person.new, person_attrs)
        import_person.populate
        import_person.email_unique?(emails_tracker)
        import_person
      end
    end

    it "validates uniqueness of emails in currently imported person set" do
      expect(import_people.first).to be_valid
      expect(import_people.second).to be_valid
      expect(import_people.third).to be_valid
      expect(import_people.fourth).to be_valid
      expect(import_people.fifth).not_to be_valid
      expect(import_people.fifth.human_errors).to start_with "Haupt-E-Mail ist bereits vergeben"
    end
  end

  context "imported values" do
    let(:person) do
      Fabricate(:person, first_name: "Peter", nickname: nil).tap do |p|
        p.phone_numbers.create!(number: "+41 44 123 45 67",
          category: contact_account_categories(:phone_number_person_landline))
      end
    end
    let(:data) do
      {first_name: "foo", nickname: "Pete",
       phone_number_landline: "+41 44 765 43 21", phone_number_mobile: "+41 77 456 78 90"}
    end
    let(:import_person) { Import::Person.new(person, data.with_indifferent_access, override: override) }

    before { import_person.populate }

    context "with keep behaviour" do
      let(:override) { false }

      it "contains only attributes blank in the database" do
        expect(import_person.imported_attributes.keys).to eq %w[nickname]
      end

      it "contains only new contact accounts" do
        expect(import_person.imported_accounts.map(&:number)).to eq ["+41 77 456 78 90"]
      end

      context "with id mapped" do
        let(:data) { {id: person.id.to_s, first_name: "foo", nickname: "Pete"} }

        it "contains id" do
          expect(import_person.imported_attributes.keys).to eq %w[id nickname]
        end
      end
    end

    context "with override behaviour" do
      let(:override) { true }

      it "contains all attributes" do
        expect(import_person.imported_attributes.keys).to eq %w[first_name nickname]
      end

      it "contains all contact accounts" do
        expect(import_person.imported_accounts.map(&:number)).to match_array ["+41 44 765 43 21", "+41 77 456 78 90"]
      end
    end

    context "for new person" do
      let(:person) { Person.new }
      let(:override) { false }

      it "contains all attributes" do
        expect(import_person.imported_attributes.keys).to eq %w[first_name nickname]
      end
    end
  end
end
