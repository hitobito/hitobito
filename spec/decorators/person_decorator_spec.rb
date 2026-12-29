#  Copyright (c) 2012-2013, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe PersonDecorator, :draper_with_helpers do
  include Rails.application.routes.url_helpers

  let(:person) { people(:top_leader) }

  subject(:decorator) { PersonDecorator.new(person) }

  its(:full_label) { should == "Top Leader, Greattown (#{person.id})" }
  its(:address_name) { should == "<strong>Top Leader</strong>" }

  context "with town and birthday" do
    let(:person) do
      Fabricate(:person, first_name: "Fra",
        last_name: "Stuck",
        nickname: "Schu",
        company_name: "Coorp",
        birthday: "3.8.76",
        town: "City")
    end

    its(:full_label) { should == "Fra Stuck / Schu, City (1976; #{person.id})" }
    its(:address_name) { should == "Coorp<br /><strong>Fra Stuck / Schu</strong>" }
    its(:additional_name) { should == "Coorp" }
  end

  context "as company" do
    let(:person) do
      Fabricate(:person, first_name: "Fra",
        last_name: "Stuck",
        nickname: "Schu",
        company_name: "Coorp",
        birthday: "3.8.76",
        town: "City",
        company: true)
    end

    its(:full_label) { should == "Coorp, City (Fra Stuck; #{person.id})" }
    its(:address_name) { should == "<strong>Coorp</strong><br />Fra Stuck" }
    its(:additional_name) { should == "Fra Stuck" }
  end

  describe "#full_label" do
    let(:person) do
      Fabricate.build(:person, first_name: "Fra", last_name: "Stuck", nickname: nil, town: nil, birthday: nil)
    end

    it "omits details and identifier for new person" do
      expect(decorator.full_label).to eq "Fra Stuck"
    end

    it "shows only identifier without birthday" do
      person.save!
      expect(decorator.full_label).to eq "Fra Stuck (#{person.id})"
    end

    context "with custom label_identifier" do
      around do |example|
        previous = PersonDecorator.label_identifier
        example.run
      ensure
        PersonDecorator.label_identifier = previous
      end

      it "uses configured attribute" do
        PersonDecorator.label_identifier = :nickname
        person.nickname = "Schu"
        expect(decorator.full_label).to eq "Fra Stuck / Schu (Schu)"
      end

      it "omits identifier if set to nil" do
        PersonDecorator.label_identifier = nil
        person.birthday = "3.8.76"
        person.save!
        expect(decorator.full_label).to eq "Fra Stuck (1976)"
      end
    end
  end

  describe "#as_typeahead" do
    it "contains full label with identifier" do
      expect(decorator.as_typeahead).to eq(id: person.id, label: "Top Leader, Greattown (#{person.id})")
    end
  end

  context "roles grouped" do
    let(:roles_grouped) { decorator.roles_grouped }

    before do
      Fabricate(Group::TopGroup::Member.name.to_sym, group: groups(:top_group), person: person)
      Fabricate(Group::BottomLayer::Member.name.to_sym, group: groups(:bottom_layer_one), person: person)
    end

    specify do
      expect(roles_grouped.size).to eq(2)
      expect(roles_grouped[groups(:top_group)].size).to eq(2)
      expect(roles_grouped[groups(:bottom_layer_one)].size).to eq(1)
    end
  end

  context "roles short" do
    before do
      Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: groups(:top_layer), person: person)
      Fabricate(Group::BottomLayer::LocalGuide.name.to_sym, group: groups(:bottom_layer_one), person: person)
    end

    it "displays only roles of the group without group name" do
      roles_short = decorator.roles_short(groups(:top_layer))
      expect(roles_short).to include("Admin")
      expect(roles_short).not_to include('<span class="muted">Top</span>')
      expect(roles_short).not_to include("Leader")
      expect(roles_short).not_to include('<span class="muted">Top / TopGroup</span>')
      expect(roles_short).not_to include("Local Guide")
      expect(roles_short).not_to include('<span class="muted">Bottom One</span>')
    end

    it "displays roles of the group and its subgroups including the group name" do
      roles_short = decorator.roles_short(groups(:top_layer).decorate, true)
      expect(roles_short).to include("Admin")
      expect(roles_short).to include('<span class="muted">Top</span>')
      expect(roles_short).to include("Leader")
      expect(roles_short).to include('<span class="muted">Top / TopGroup</span>')
      expect(roles_short).to include("Local Guide")
      expect(roles_short).to include('<span class="muted">Bottom One</span>')
    end

    it "does not display roles in groups which are not subgroups" do
      roles_short = decorator.roles_short(groups(:bottom_layer_one).decorate, true)
      expect(roles_short).not_to include("Admin")
      expect(roles_short).not_to include('<span class="muted">Top</span>')
      expect(roles_short).not_to include("Leader")
      expect(roles_short).not_to include('<span class="muted">Top / TopGroup</span>')
      expect(roles_short).to include("Local Guide")
      expect(roles_short).to include('<span class="muted">Bottom One</span>')
    end
  end

  context "participations" do
    it "pending_applications returns participations that are not active" do
      dates = [
        Fabricate(:event_date, start_at: 10.days.from_now.to_date, finish_at: 18.days.from_now.to_date),
        Fabricate(:event_date, start_at: 20.days.from_now.to_date, finish_at: 21.days.from_now.to_date)
      ]
      course = Fabricate(:course, groups: [groups(:top_layer)], dates: dates)
      participation = Fabricate(:event_participation, event: course, participant: person)
      application = Fabricate(:event_application, priority_1: course, participation: participation)

      expect(subject.pending_applications).to eq [application]
    end

    it "pending_applications does not return past events" do
      dates = [Fabricate(:event_date, start_at: 10.days.ago, finish_at: 8.days.ago)]
      course = Fabricate(:course, groups: [groups(:top_layer)], dates: dates)
      participation = Fabricate(:event_participation, event: course, participant: person, active: true)
      Fabricate(:event_application, priority_1: course, participation: participation)

      expect(subject.pending_applications).to be_empty
    end

    it "upcoming_events returns participations that are active" do
      dates = [Fabricate(:event_date, start_at: 2.days.from_now, finish_at: 5.days.from_now)]
      course = Fabricate(:course, groups: [groups(:top_layer)], dates: dates)
      Fabricate(:event_participation, event: course, participant: person, active: true)

      expect(subject.upcoming_events).to eq [course]
    end

    it "upcoming_events does not return past events" do
      dates = [Fabricate(:event_date, start_at: 10.days.ago, finish_at: 8.days.ago)]
      course = Fabricate(:course, groups: [groups(:top_layer)], dates: dates)
      Fabricate(:event_participation, event: course, participant: person, active: true)

      expect(subject.upcoming_events).to be_empty
    end

    describe "#upcoming_participations_by_event_type" do
      subject(:upcoming_participations_by_event_type) do
        decorator.upcoming_participations_by_event_type
      end

      let!(:course_participation) do
        Fabricate(
          :event_participation,
          event: events(:top_course),
          participant: person,
          active: true
        )
      end
      let!(:event_participation) do
        Fabricate(
          :event_participation,
          event: events(:top_event),
          participant: person,
          active: true
        )
      end

      before do
        event_dates(:first).update!(start_at: 2.days.from_now)
        event_dates(:second).update!(start_at: 2.days.from_now)
      end

      it "returns active participations grouped by event class" do
        is_expected.to match({
          Event => [event_participation],
          Event::Course => [course_participation]
        })
      end

      it "does not return inactive participations" do
        course_participation.update_column(:active, false)
        event_participation.update_column(:active, false)

        is_expected.to be_empty
      end

      it "does not return past events" do
        course_participation.event.dates.update_all(start_at: 10.days.ago)

        is_expected.to match({
          Event => [event_participation]
        })
      end
    end

    describe "#upcoming_manageds_participations_by_event" do
      subject(:upcoming_manageds_participations_by_event) do
        decorator.upcoming_manageds_participations_by_event.transform_keys(&:object)
      end

      let(:managed) do
        Fabricate(:person).tap { |managed| PeopleManager.create!(manager: person, managed:) }
      end
      let(:other_managed) do
        Fabricate(:person).tap { |managed| PeopleManager.create!(manager: person, managed:) }
      end
      let!(:managed_course_participation) do
        Fabricate(
          :event_participation,
          event: events(:top_course),
          participant: managed,
          active: true
        )
      end
      let!(:other_managed_course_participation) do
        Fabricate(
          :event_participation,
          event: events(:top_course),
          participant: other_managed,
          active: true
        )
      end
      let!(:managed_event_participation) do
        Fabricate(
          :event_participation,
          event: events(:top_event),
          participant: managed,
          active: true
        )
      end

      before do
        event_dates(:first).update!(start_at: 2.days.from_now)
        event_dates(:second).update!(start_at: 2.days.from_now)
      end

      it "returns active participations of manageds grouped by event" do
        is_expected.to match({
          events(:top_course) => match_array(
            [managed_course_participation, other_managed_course_participation]
          ),
          events(:top_event) => [managed_event_participation]
        })
      end

      it "does not return inactive participations" do
        managed_course_participation.update_column(:active, false)
        other_managed_course_participation.update_column(:active, false)
        managed_event_participation.update_column(:active, false)

        is_expected.to be_empty
      end

      it "does not return past events" do
        events(:top_course).dates.update_all(start_at: 10.days.ago)

        is_expected.to match({
          events(:top_event) => [managed_event_participation]
        })
      end

      context "without show permission" do
        let(:current_user) { Fabricate(:person) }

        it "does not return participation" do
          is_expected.to be_empty
        end
      end
    end
  end

  context "layer group" do
    let(:label) { decorator.layer_group_label }

    it "creates link for group layer" do
      expect(label).to match(/Top/)
      expect(label).to match(/#{groups(:top_layer).id}/)
    end

    it "empty string if no group layer" do
      person.update!(primary_group: nil)
      expect(label).to be nil
    end
  end

  describe "picture_full_url" do
    let(:logo) { Rails.root.join("spec", "fixtures", "files", "images", "logo.png") }

    it "has fallback picture" do
      expected_path = ActionController::Base.helpers.image_path(person.picture_default)
      expect(decorator.picture_full_url).to eq "http://test.host#{expected_path}"
    end

    it "has redirect url to store image" do
      attached_person_picture = person.picture.attach(Rack::Test::UploadedFile.new(logo, "image/png"))
      expect(attached_person_picture.record).to eq person
      expect(attached_person_picture.name).to eq "picture"
      expect(decorator.picture_full_url).to start_with "http://test.host/rails/active_storage/blobs/redirect"
    end
  end
end
