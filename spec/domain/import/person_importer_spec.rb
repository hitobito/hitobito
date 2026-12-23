#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"
describe Import::PersonImporter do
  include CsvImportMacros

  let(:group) { groups(:top_group) }
  let(:role_type) { Group::TopGroup::Leader }
  let(:importer) do
    importer = Import::PersonImporter.new(data, group, role_type, can_manage_tags: can_manage_tags)
    importer.user_ability = Ability.new(people(:top_leader))
    importer
  end
  let(:can_manage_tags) { true }

  subject { importer }

  context "minimal" do
    let(:data) { [{first_name: "foo"}] }

    it "creates person" do
      expect { subject.import }.to change(Person, :count).by(1)
    end

    it "creates role" do
      expect { subject.import }.to change(Role, :count).by(1)
    end
  end

  context "role attributes" do
    let(:data) {
      [{first_name: "foo", start_on: "2024-11-23", end_on: "2025-12-31"}]
    }

    let(:role) { Person.find_by(first_name: "foo").roles.with_inactive.last }

    it "sets role start date and end date" do
      travel_to(Time.zone.local(2025, 11, 12)) do
        subject.import
        expect(role.start_on).to eq Date.new(2024, 11, 23)
        expect(role.end_on).to eq Date.new(2025, 12, 31)
      end
    end

    it "uses defaults when blank" do
      data[0][:start_on] = nil
      data[0][:end_on] = nil
      subject.import
      expect(role.start_on).to eq Date.current
      expect(role.end_on).to be_nil
    end

    it "uses defaults when missing" do
      data[0].delete(:start_on)
      data[0].delete(:end_on)
      subject.import
      expect(role.start_on).to eq Date.current
      expect(role.end_on).to be_nil
    end
  end

  context "creates associations" do
    let(:data) do
      [{first_name: "foo",
        social_account_facebook: "foobar",
        phone_number_work: "+41 44 123 45 67",
        tags: "foo"}]
    end

    it "creates social account" do
      expect { subject.import }.to change(SocialAccount, :count).by(1)
    end

    it "creates phone number" do
      expect { subject.import }.to change(PhoneNumber, :count).by(1)
    end

    context "can manage tags" do
      it "creates tag" do
        expect { subject.import }.to change(ActsAsTaggableOn::Tagging, :count).by(1)
      end
    end

    context "cannot manage tags" do
      let(:can_manage_tags) { false }

      it "does not create tag" do
        expect { subject.import }.not_to change(ActsAsTaggableOn::Tagging, :count)
      end
    end
  end

  context "ignored tags" do
    let(:data) { [{first_name: "foo", tags: "a, b"}, {first_name: "bar", tags: "B, c"}] }

    before { Fabricate(:tag, name: "c") }

    it "is empty by default" do
      expect(importer.ignored_tags).to eq []
    end

    it "lists unknown tags of all rows once if they may not be created" do
      importer.options[:can_create_tags] = false
      expect(importer.ignored_tags).to eq %w[a b]
    end
  end

  context "records successful and failed imports" do
    let(:data) {
      [{first_name: "foobar", email: "foo@bar.net"}, {first_name: "foobar", zip_code: "asdf", country: "CH"}]
    }

    it "creates only first record" do
      expect { subject.import }.to change(Person, :count).by(1)
    end

    context "result" do
      before { importer.import }

      its(:new_count) { should eq 1 }
      its(:failure_count) { should eq 1 }
    end

    context "base error" do
      let(:data) { [{}] }

      before { importer.import }

      its("errors.first") { should eq "Zeile 1: Bitte geben Sie einen Namen ein" }
    end

    context "zip_code validation" do
      before { importer.import }

      its("errors.first") { should eq "Zeile 2: PLZ ist nicht gültig" }
    end
  end

  context "duplicate emails" do
    let(:emails) { ["foo@bar.com", "", nil, "bar@foo.com", "foo@bar.com"] }
    let(:data) {
      emails.map { |email|
                   # rubocop:todo Layout/IndentationWidth
                   Fabricate.build(:person, email: email).attributes.select { |attr|
     # rubocop:enable Layout/IndentationWidth
     attr =~ /name|email/ # rubocop:todo Layout/IndentationWidth
                   }
      }
    }

    before { importer.import }

    its(:errors) { should have(1).item }
    its("errors.last") { should start_with "Zeile 5: Haupt-E-Mail ist bereits vergeben" }
  end

  context "existing tags" do
    let(:attrs) { {first_name: "Paul", tag_list: ["Responsible:John"]} }
    let(:data) { [{first_name: "Paul", tags: "responsible: john, lang: de"}] }
    let(:person) { @person.reload }

    before do
      @person = Fabricate(:person, attrs)
      importer.import
    end

    it "parses tags before assigning" do
      expect(person.tags.count).to eq(2)
      expect(person.tag_list).to contain_exactly("Responsible:John", "lang:de")
    end
  end

  context "doublettes" do
    let(:attrs) { {first_name: "foobar", email: "foo@bar.net"} }
    let(:data) { [attrs.merge(email: "bar@foo.net")] }
    let(:person) { @person.reload }

    before { @person = Fabricate(:person, attrs) }

    subject { person }

    context "adds role, does not update email" do
      before { importer.import }

      its(:email) { should eq "foo@bar.net" }
      its("roles.size") { should eq 1 }
      it "updates double and success count" do
        expect(importer.update_count).to eq 1
        expect(importer.new_count).to eq 0
        expect(importer.request_people.size).to eq 0
      end
    end

    context "does not duplicate role" do
      before do
        role = person.roles.new
        role.group = group
        role.type = role_type.sti_name
        role.save!
        importer.import
        person.reload
      end

      its(:email) { should eq "foo@bar.net" }
      its("roles.size") { should eq 1 }
    end

    context "marks multiple" do
      before {
        Fabricate(:person, attrs.merge(email: "asdf@asdf.net"))
        importer.import
      }

      subject { importer }

      its(:errors) { should eq ["Zeile 1: 2 Treffer in Duplikatserkennung."] }
      it "does not change person" do
        expect(person.reload.roles.size).to eq 0
      end
    end

    context "person loaded multiple times via doublette finder" do
      let(:attrs) { {email: "foo@bar.net", nickname: "", last_name: ""} }
      let(:data) do
        [{email: "foo@bar.net", nickname: "nickname", town: "Bern", social_account_x_twitter: "msn"},
          {email: "foo@bar.net", last_name: "last_name", town: "Muri", social_account_facebook: "skype"}]
      end

      before { importer.import }

      its("roles.size") { should eq 1 }
      its(:nickname) { should eq "nickname" }
      its(:last_name) { should eq "last_name" }
      its(:town) { should eq "Bern" }
      its("social_accounts.size") { should eq 2 }
    end
  end

  context "with person add requests" do
    let(:role_type) { Group::BottomGroup::Member }

    let(:user) { Fabricate(Group::BottomLayer::Leader.name, group: groups(:bottom_layer_one)).person }
    let(:person) { Fabricate(Group::TopGroup::LocalSecretary.name, group: groups(:top_group)).person }
    let(:group) { groups(:bottom_group_one_one) }

    before do
      importer.user_ability = Ability.new(user)
      groups(:top_layer).update_column(:require_person_add_requests, true)
    end

    context "records successful and failed imports" do
      let(:data) do
        [{first_name: "foobar", email: "foo@bar.net"},
          {first_name: "foobar", zip_code: "asdf", country: "CH"},
          {first_name: person.first_name, email: person.email, town: "Wabern"}]
      end

      it "creates only first record" do
        expect { subject.import }.to change(Person, :count).by(1)
      end

      it "creates request" do
        subject.import

        expect(subject.request_people.size).to eq(1)
        expect(subject.failure_count).to eq(1)
        expect(subject.update_count).to eq(0)

        expect(person.reload.roles.count).to eq(1)
        expect(person.town).not_to eq("Wabern")
        request = person.add_requests.first
        expect(request.body_id).to eq(group.id)
        expect(request.role_type).to eq(role_type.sti_name)
      end

      it "creates role if person already visible" do
        Fabricate(Group::TopGroup::Member.name, group: groups(:top_group), person: user)
        u = Person.find(user.id)
        importer.user_ability = Ability.new(u)

        subject.import

        expect(subject.request_people.size).to eq(0)
        expect(subject.update_count).to eq(1)
        expect(subject.failure_count).to eq(1)

        expect(person.reload.roles.count).to eq(2)
        expect(person.town).to eq("Wabern")
        role = person.roles.last
        expect(role.group_id).to eq(group.id)
      end

      it "does not inform about existing request" do
        Person::AddRequest::Group.create!(
          person: person,
          requester: Fabricate(:person),
          body: group,
          role_type: Group::BottomGroup::Leader.sti_name
        )

        subject.import

        expect(subject.request_people.size).to eq(1)
        expect(subject.failure_count).to eq(1)
        expect(subject.update_count).to eq(0)

        expect(person.reload.roles.count).to eq(1)
        expect(person.add_requests.count).to eq(1)
      end
    end
  end

  context "with id mapped" do
    let(:new_id) { Person.maximum(:id) + 1000 }

    context "existing person" do
      let!(:existing) { Fabricate(:person, first_name: "Existing", town: nil) }
      let(:data) { [{id: existing.id, first_name: "Changed", town: "Zürich"}] }

      it "updates person found by id, filling only blank attributes" do
        expect { subject.import }.not_to change(Person, :count)
        expect(existing.reload.first_name).to eq "Existing"
        expect(existing.town).to eq "Zürich"
      end

      it "counts as update" do
        subject.import
        expect(importer.update_count).to eq 1
        expect(importer.new_count).to eq 0
      end

      it "does not move the pk sequence backwards" do
        Person.connection.execute(
          "SELECT setval(pg_get_serial_sequence('people', 'id'), #{new_id})"
        )
        subject.import
        expect(Fabricate(:person).id).to be > new_id
      end

      context "with override behaviour" do
        let(:importer) do
          importer = Import::PersonImporter.new(data, group, role_type,
            can_manage_tags: can_manage_tags, override: true)
          importer.user_ability = Ability.new(people(:top_leader))
          importer
        end

        it "overwrites existing attributes" do
          subject.import
          expect(existing.reload.first_name).to eq "Changed"
        end
      end
    end

    context "new person" do
      let(:data) { [{id: new_id, first_name: "Newbie"}] }

      it "creates person with the given id" do
        expect { subject.import }.to change(Person, :count).by(1)
        expect(Person.find(new_id).first_name).to eq "Newbie"
      end

      it "resets the pk sequence so subsequent people get free ids" do
        subject.import
        expect { Fabricate(:person) }.not_to raise_error
      end
    end

    context "multiple existing people" do
      let!(:existing) { Fabricate.times(3, :person) }
      let(:data) { existing.map { |person| {id: person.id, town: "Zürich"} } }

      it "loads them with a single query" do
        importer
        expect { importer.people }.to make.db_queries.with("Person Load" => 1)
      end
    end

    context "duplicate detection" do
      let!(:dup1) { Fabricate(:person, first_name: "Foo", last_name: "Bar") }
      let!(:dup2) { Fabricate(:person, first_name: "Foo", last_name: "Bar") }
      let(:data) { [{id: dup2.id, first_name: "Foo", last_name: "Bar", town: "Zürich"}] }

      it "is disabled, id is the only match criterion" do
        expect { subject.import }.not_to change(Person, :count)
        expect(importer.errors).to be_empty
        expect(dup2.reload.town).to eq "Zürich"
      end
    end

    context "row without id" do
      let(:data) { [{id: new_id, first_name: "A"}, {id: nil, first_name: "B"}] }

      it "aborts the whole import" do
        expect { subject.import }.not_to change(Person, :count)
        expect(subject.import).to eq false
        expect(importer.errors).to eq ["Keine ID in Zeile(n): 2"]
      end
    end

    context "duplicate ids" do
      let(:data) { [{id: new_id, first_name: "A"}, {id: new_id, first_name: "B"}] }

      it "aborts the whole import" do
        expect { subject.import }.not_to change(Person, :count)
        expect(subject.import).to eq false
        expect(importer.errors).to eq ["ID mehrmals vergeben: #{new_id}"]
      end

      context "differing only in leading zeros" do
        let(:data) { [{id: new_id.to_s, first_name: "A"}, {id: "00#{new_id}", first_name: "B"}] }

        it "aborts the whole import" do
          expect { subject.import }.not_to change(Person, :count)
          expect(subject.import).to eq false
          expect(importer.errors).to eq ["ID mehrmals vergeben: #{new_id}"]
        end
      end
    end

    context "invalid ids" do
      let(:data) do
        [{id: new_id, first_name: "A"},
          {id: "abc", first_name: "B"},
          {id: "0", first_name: "C"},
          {id: "-5", first_name: "D"},
          {id: "12.5", first_name: "E"},
          {id: "99999999999", first_name: "F"}]
      end

      it "aborts the whole import" do
        expect { subject.import }.not_to change(Person, :count)
        expect(subject.import).to eq false
        expect(importer.errors).to eq ["Ungültige ID in Zeile(n): 2, 3, 4, 5, 6"]
      end
    end
  end

  context "list file" do
    let(:parser) { Import::CsvParser.new(File.read(path(:list))) }
    let(:mapping) { headers_mapping(parser) }
    let(:data) { parser.map_data(mapping) }
    let(:imported) { Person.order(:id).last }

    before { parser.parse }

    context "importer reports errors" do
      before { importer.import }

      subject { importer }

      its(:errors) { should include "Zeile 1: Firmenname muss ausgefüllt werden" }
      its(:errors) { should include "Zeile 2: Land ist kein gültiger Wert, Firmenname muss ausgefüllt werden" }
      its(:errors) { should include "Zeile 4: PLZ ist nicht gültig" }
      its(:errors) { should have(3).items }
    end

    context "imported person" do
      before { expect { importer.import }.to change { Person.count }.by(1) }

      subject { imported }

      its(:first_name) { should eq "Ramiro" }
      its(:last_name) { should eq "Brown" }
      its(:additional_information) { should be_present }
      its(:company) { should eq true }
      its(:company_name) { should eq "Mrs. Jalon Kling" }
      its(:email) { should eq "ramiro_brown@example.com" }
      its(:street) { should eq "Georgette Circles" }
      its(:housenumber) { should eq "1649" }
      its(:zip_code) { should eq "7202" }
      its(:town) { should be_blank }
      its(:gender) { should eq "m" }
      its(:additional_information) { should be_present }

      context "phone numbers" do
        subject { imported.phone_numbers }

        its(:size) { should eq 4 }
        its("first.category") { should eq contact_account_categories(:phone_number_person_mobile) }
        its("first.number") { should eq "+41 800 123 333" }

        its("second.category") { should eq contact_account_categories(:phone_number_person_landline) }
        its("second.number") { should eq "+49 3445 56783214" }

        its("third.category") { should eq contact_account_categories(:phone_number_person_work) }
        its("third.number") { should eq "+41 77 901 23 45" }

        its("fourth.category") { should eq contact_account_categories(:phone_number_person_other) }
        its("fourth.number") { should eq "+41 78 098 76 54" }
      end

      context "social accounts" do
        subject { imported.social_accounts.order(:id) }

        its(:size) { should eq 3 }
        its("first.category") { should eq contact_account_categories(:social_account_person_facebook) }
        its("first.name") { should eq "florida_armstrong" }

        its("second.category") { should eq contact_account_categories(:social_account_person_x_twitter) }
        its("second.name") { should eq "reyes_mckenzie" }

        its("third.category") { should eq contact_account_categories(:social_account_person_other) }
        its("third.name") { should eq "colliäs.com" }
      end

      context "tags" do
        subject { imported.tags }

        its(:size) { should eq 2 }
        its("first.name") { should eq "foo" }
        its("second.name") { should eq "bar" }
      end
    end
  end
end
