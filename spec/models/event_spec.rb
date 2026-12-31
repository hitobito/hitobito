# frozen_string_literal: true

#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.
require "spec_helper"

describe Event do
  let(:event) { events(:top_course) }

  context "#participations" do
    let(:event) { events(:top_event) }

    subject do
      Fabricate(Event::Role::Leader.name.to_sym,
        participation: Fabricate(:event_participation, event: event))
      3.times do
        Fabricate(Event::Role::Participant.name.to_sym,
          participation: Fabricate(:event_participation, event: event))
      end
      event.reload
    end

    its(:participant_count) { should == 3 }

    it "#maximum_participants_reached? is true when more participants than allowed" do
      subject.update!(maximum_participants: 2)
      expect(subject.maximum_participants_reached?).to be_truthy
    end

    it "#maximum_participants_reached? is true when exactly enough participants" do
      subject.update!(maximum_participants: 3)
      expect(subject.maximum_participants_reached?).to be_truthy
    end

    it "#maximum_participants_reached? only checks for participant event roles" do
      subject.update!(maximum_participants: 4)
      expect(subject.maximum_participants_reached?).to be_falsey

      Fabricate(Event::Role::Leader.name.to_sym,
        participation: Fabricate(:event_participation, event: event))
      event.reload
      expect(subject.maximum_participants_reached?).to be_falsey
    end

    it "#maximum_participants_reached? is false when not enough participants" do
      subject.update!(maximum_participants: 10)
      expect(subject.maximum_participants_reached?).to be_falsey
    end

    it "#maximum_participants_reached? is false when maximum_participants is not defined" do
      expect(subject.maximum_participants_reached?).to be_falsey
    end
  end

  it "to_s returns default string name when no translation exists" do
    Event::Translation.where(event_id: event.id).destroy_all
    expect(event.reload.to_s).to eq "[Kein Name]"
  end

  context "#application_possible?" do
    context "without opening and closing dates" do
      it "is open without maximum participant" do
        is_expected.to be_application_possible
      end

      it "is closed when maximum participants is reached" do
        subject.maximum_participants = 20
        subject.participant_count = 20
        is_expected.not_to be_application_possible
      end

      it "is open when maximum participants is not yet reached" do
        subject.maximum_participants = 20
        subject.participant_count = 19
        is_expected.to be_application_possible
      end
    end

    context "with closing date in the future" do
      before { subject.application_closing_at = Time.zone.today + 1 }

      it "is open without maximum participant" do
        is_expected.to be_application_possible
      end

      it "is closed when maximum participants is reached" do
        subject.maximum_participants = 20
        subject.participant_count = 20
        is_expected.not_to be_application_possible
      end
    end

    context "with closing date today" do
      before { subject.application_closing_at = Time.zone.today }

      it "is open without maximum participant" do
        is_expected.to be_application_possible
      end

      it "is closed when maximum participants is reached" do
        subject.maximum_participants = 20
        subject.participant_count = 20
        is_expected.not_to be_application_possible
      end
    end

    context "with closing date in the past" do
      before { subject.application_closing_at = Time.zone.today - 1 }

      it "is closed without maximum participant" do
        is_expected.not_to be_application_possible
      end

      it "is closed when maximum participants is reached" do
        subject.maximum_participants = 20
        subject.participant_count = 20
        is_expected.not_to be_application_possible
      end
    end

    context "with opening date in the past" do
      before { subject.application_opening_at = Time.zone.today - 1 }

      it "is open without maximum participant" do
        is_expected.to be_application_possible
      end

      it "is closed when maximum participants is reached" do
        subject.maximum_participants = 20
        subject.participant_count = 20
        is_expected.not_to be_application_possible
      end
    end

    context "with opening date today" do
      before { subject.application_opening_at = Time.zone.today }

      it "is open without maximum participant" do
        is_expected.to be_application_possible
      end

      it "is closed when maximum participants is reached" do
        subject.maximum_participants = 20
        subject.participant_count = 20
        is_expected.not_to be_application_possible
      end
    end

    context "with opening date in the future" do
      before { subject.application_opening_at = Time.zone.today + 1 }

      it "is closed without maximum participant" do
        is_expected.not_to be_application_possible
      end
    end

    context "with opening and closing dates" do
      before do
        subject.application_opening_at = Time.zone.today - 2
        subject.application_closing_at = Time.zone.today + 2
      end

      it "is open" do
        is_expected.to be_application_possible
      end

      it "is closed when maximum participants is reached" do
        subject.maximum_participants = 20
        subject.participant_count = 20
        is_expected.not_to be_application_possible
      end

      it "is open when maximum participants is not yet reached" do
        subject.maximum_participants = 20
        subject.participant_count = 19
        is_expected.to be_application_possible
      end
    end

    context "with opening and closing dates in the future" do
      before do
        subject.application_opening_at = Time.zone.today + 1
        subject.application_closing_at = Time.zone.today + 2
      end

      it "is closed" do
        is_expected.not_to be_application_possible
      end
    end

    context "with opening and closing dates in the past" do
      before do
        subject.application_opening_at = Time.zone.today - 2
        subject.application_closing_at = Time.zone.today - 1
      end

      it "is closed" do
        is_expected.not_to be_application_possible
      end
    end
  end

  context "finders and scopes" do
    context ".in_year" do
      context "one date" do
        before { set_start_finish(event, "2000-01-02") }

        it "uses dates create_at to determine if event matches" do
          expect(Event.in_year(2000).size).to eq 1
          expect(Event.in_year(2001)).not_to be_present
          expect(Event.in_year(2000).first).to eq event
          expect(Event.in_year("2000").first).to eq event
        end
      end

      context "starting at last day of year and another date in the following year" do
        before { set_start_finish(event, "2010-12-31 17:00") }
        before { set_start_finish(event, "2011-01-20") }

        it "finds event in old year" do
          expect(Event.in_year(2010)).to eq([event])
        end

        it "finds event in following year" do
          expect(Event.in_year(2011)).to eq([event])
        end

        it "does not find event in past year" do
          expect(Event.in_year(2009)).to be_blank
        end
      end
    end

    context ".before_or_on" do
      it "excludes events starting after date" do
        expect(Event.before_or_on(Date.new(2012, 2, 28))).to be_empty
      end

      it "includes events starting before date" do
        expect(Event.before_or_on(Date.new(2012, 3, 2))).to have(2).items
      end

      it "includes events starting on date" do
        expect(Event.before_or_on(Date.new(2012, 3, 1))).to have(2).items
      end

      it "includes event if any date is before" do
        event.dates.create!(start_at: "2012-2-1")
        expect(Event.before_or_on(Date.new(2012, 2, 28))).to have(1).items
      end
    end

    context ".after_or_on" do
      it "excludes events starting before date" do
        expect(Event.after_or_on(Date.new(2012, 3, 2))).to be_empty
      end

      it "includes events starting after date" do
        expect(Event.after_or_on(Date.new(2012, 2, 28))).to have(2).items
      end

      it "includes events starting on date" do
        expect(Event.after_or_on(Date.new(2012, 3, 1))).to have(2).items
      end

      it "includes event if any date is after" do
        event.dates.create!(start_at: "2012-3-3")
        expect(Event.after_or_on(Date.new(2012, 3, 2))).to have(1).items
      end

      it "does find running event" do
        event.dates.create(start_at: 2.days.ago, finish_at: Time.zone.now)
        expect(Event.after_or_on).to eq [event]
      end

      it "does find event ending at 5 to 12" do
        event.dates.create(start_at: 2.days.ago,
          finish_at: Time.zone.now.midnight + 23.hours + 55.minutes)
        expect(Event.after_or_on).to eq [event]
      end

      it "does not find event ending at 5 past 12" do
        event.dates.create(start_at: 2.days.ago, finish_at: Time.zone.now.midnight - 5.minutes)
        expect(Event.after_or_on).to be_blank
      end

      it "does find event with only start date" do
        event.dates.create(start_at: 1.day.from_now)
        expect(Event.after_or_on).to eq [event]
      end

      it "does find event with only start date" do
        event.dates.create(start_at: Time.zone.now.midnight + 5.minutes)
        expect(Event.after_or_on).to eq [event]
      end
    end

    context "between" do
      it "finds nothing if params nil" do
        event.dates.create(start_at: 1.year.ago, finish_at: 1.year.from_now)
        expect(Event.between(nil, nil)).to be_blank
        expect(Event.between(nil, Time.zone.now)).to be_blank
        expect(Event.between(Time.zone.now, nil)).to be_blank
      end

      context "event with end and start date" do
        before do
          event.dates.create(start_at: 1.day.from_now, finish_at: 10.days.from_now)
        end

        it "finds event with start_at overlay" do
          expect(Event.between(Time.zone.now, 2.days.from_now)).to eq [event]
        end

        it "finds event with finish_at overlay" do
          expect(Event.between(9.days.from_now, 11.days.from_now)).to eq [event]
        end

        it "finds event where start and finish_at is between dates" do
          expect(Event.between(Time.zone.now, 11.days.from_now)).to eq [event]
        end

        it "finds event if the overlap is between start and finish_at" do
          expect(Event.between(2.days.from_now, 9.days.from_now)).to eq [event]
        end

        it "does not find event if finish_at before start date" do
          expect(Event.between(11.days.from_now, 20.days.from_now)).to be_blank
        end

        it "does not find event if start_at after end date" do
          expect(Event.between(1.day.ago, Time.zone.now)).to be_blank
        end
      end

      context "event with only start date" do
        before do
          event.dates.create(start_at: 1.day.from_now)
        end

        it "finds event with start_at overlay" do
          expect(Event.between(Time.zone.now, 2.days.from_now)).to eq [event]
        end
      end
    end

    context "places_available" do
      let(:where_condition) do
        described_class.places_available
          .to_sql.sub(/.*(WHERE.*)$/, '\1')
      end

      it "checks the maximum_participants" do
        expect(where_condition)
          .to match(/COALESCE\(events.maximum_participants, 0\) = 0/)
      end

      it "compares the participant_count to the maximum_participants" do
        expect(where_condition)
          .to match("participant_count < events.maximum_participants")
      end
    end

    context "future" do
      before do
        event.dates.destroy_all
      end

      it "includes event with start_at in the future" do
        event.dates.create!(start_at: 1.day.from_now)
        expect(Event.future).to include event
      end

      it "includes event with finish_at in the future even if start_at is in the past" do
        event.dates.create!(start_at: 1.day.ago, finish_at: 1.day.from_now)
        expect(Event.future).to include event
      end

      it "does not include event in the past" do
        event.dates.create!(start_at: 2.days.ago, finish_at: 1.day.ago)
        expect(Event.future).not_to include event
      end

      it "does not include event with only a past start_at and no finish_at" do
        event.dates.create!(start_at: 1.day.ago)
        expect(Event.future).not_to include event
      end

      it "does not include event twice if it has multiple dates" do
        event.dates.create!(start_at: 1.day.from_now)
        event.dates.create!(start_at: 3.days.from_now)

        expect(Event.future.count).to eq 1
      end
    end

    context "application_period_open" do
      it "includes event without opening or closing date" do
        event.update!(application_opening_at: nil, application_closing_at: nil)
        expect(Event.application_period_open).to include event
      end

      it "includes event within opening and closing date" do
        event.update!(application_opening_at: 1.day.ago, application_closing_at: 1.day.from_now)
        expect(Event.application_period_open).to include event
      end

      it "includes event with opening date today" do
        event.update!(application_opening_at: Time.zone.today)
        expect(Event.application_period_open).to include event
      end

      it "includes event with closing date today" do
        event.update!(application_closing_at: Time.zone.today)
        expect(Event.application_period_open).to include event
      end

      it "does not include event with opening date in the future" do
        event.update!(application_opening_at: 1.day.from_now)
        expect(Event.application_period_open).not_to include event
      end

      it "does not include event with closing date in the past" do
        event.update!(application_closing_at: 1.day.ago)
        expect(Event.application_period_open).not_to include event
      end
    end
  end

  context "validations" do
    subject { event }

    it "is not valid without event name" do
      e = Event.new(groups: [groups(:top_layer)],
        dates: [Event::Date.new(start_at: Time.zone.now)])
      expect(e).to have(1).error_on(:name)
    end

    it "is not valid without event_dates" do
      event.dates.clear
      expect(event.valid?).to be_falsey
      expect(event.errors[:dates]).to be_present
    end

    it "is valid with application closing after opening" do
      subject.application_opening_at = Time.zone.today - 5
      subject.application_closing_at = Time.zone.today + 5
      subject.valid?

      is_expected.to be_valid
    end

    it "is not valid with application closing before opening" do
      subject.application_opening_at = Time.zone.today - 5
      subject.application_closing_at = Time.zone.today - 6

      is_expected.not_to be_valid
    end

    it "is valid with application closing and without opening" do
      subject.application_closing_at = Time.zone.today - 6

      is_expected.to be_valid
    end

    it "is valid with application opening and without closing" do
      subject.application_opening_at = Time.zone.today - 6

      is_expected.to be_valid
    end

    it "requires groups" do
      subject.group_ids = []

      is_expected.to have(1).error_on(:group_ids)
    end

    it "is valid if visible_contact_attributes contains valid values" do
      subject.contact = people(:top_leader)
      subject.visible_contact_attributes = ["name"]
      is_expected.to be_valid
    end

    it "is invalid if visible_contact_attributes contains invalid values" do
      subject.contact = people(:top_leader)
      subject.visible_contact_attributes = ["invalidvalue"]
      is_expected.not_to be_valid
      expect(subject.errors.full_messages).to eq ["Anzeigeoptionen (Kontaktperson) ist kein gültiger Wert"]
    end

    it "does not validate visible_contact_attributes when contact is blank" do
      subject.visible_contact_attributes = ["invalidvalue"]
      is_expected.to be_valid
    end

    it "is invalid with attachments in description" do
      subject.description = "<div>Some content</div>" \
        '<action-text-attachment sgid="invalid" content-type="image/png"></action-text-attachment>'
      is_expected.not_to be_valid
      expect(subject.errors[:description]).to include(I18n.t("errors.messages.attachments_not_allowed"))
    end

    it "tells whether a contact attribute is visible" do
      subject.visible_contact_attributes = ["name"]
      expect(subject.contact_attribute_visible?(:name)).to eq true
      expect(subject.contact_attribute_visible?("email")).to eq false
    end

    context "expects the guest_limit to be a positive number, specifically" do
      it "is not a negative number" do
        subject.guest_limit = -1
        is_expected.not_to be_valid
      end

      it "is not a string" do
        subject.guest_limit = "one"
        is_expected.not_to be_valid
      end

      it "accepts a positive number" do
        subject.guest_limit = 5
        is_expected.to be_valid
      end
    end
  end

  describe "#init_questions" do
    let(:global_questions) { Event::Question.global }

    it "adds 3 default questions" do
      e = Event.new(groups: [groups(:top_layer)])
      e.init_questions
      expect(global_questions.size).to eq(3)
      expect(e.application_questions.size).to eq(global_questions.size)
    end

    it "adds default questions with available translations" do
      e = Fabricate.build(:event, dates_attributes: [{start_at: Time.zone.today}])
      e.init_questions
      e.save!

      q = e.questions.first

      expect(q.question_translations).to eq({
        "de" => "Ich habe folgendes ÖV Abo",
        "en" => nil,
        "fr" => "J'ai l'abonnement de transports publics suivant",
        "it" => nil
      })

      expect(q.choices_translations).to eq({
        "de" => "GA, Halbtax / unter 16, keine Vergünstigung",
        "en" => nil,
        "fr" => "AG, demi-tarif / moins de 16 ans, pas de réduction",
        "it" => nil
      })
    end

    it "adds default questions to lower layers if inherit true" do
      Event::QuestionTemplate.update_all(inherit: true)

      e = Event.new(groups: [groups(:bottom_group_one_one)])
      e.init_questions

      expect(global_questions.size).to eq(3)
      expect(e.application_questions.size).to eq(global_questions.size)
    end

    it "does not add default questions to lower layers if inherit false" do
      Event::QuestionTemplate.update_all(inherit: false)

      e = Event.new(groups: [groups(:bottom_group_one_one)])
      e.init_questions

      expect(e.application_questions.size).to eq(0)
    end

    it "does not add default question of another layer hierarchy tree" do
      # Set inherit to true to actually check to not add in a different hierarchy
      # and not only deeper inside the current hierarchy
      Event::QuestionTemplate.update_all(inherit: true)

      Event::QuestionTemplate.update_all(group_id: groups(:bottom_layer_two).id)
      e = Event.new(groups: [groups(:top_layer)])
      e.init_questions
      expect(e.application_questions.size).to eq(0)
    end

    it "does not add default question for different event type" do
      Event::QuestionTemplate.update_all(event_type: "Event::Course")
      e = Event.new(groups: [groups(:top_layer)])
      e.init_questions
      expect(e.application_questions.size).to eq(0)
    end

    it "adds default question positions by layer" do
      Event::QuestionTemplate.update_all(inherit: true)
      ga, schub, vegi = event_question_templates(:ga_template, :schub_template, :vegi_template)
      ga.update!(group: groups(:bottom_layer_one))
      vegi.question.update!(admin: true)

      e = Event.new(groups: [groups(:bottom_group_one_one)])
      e.init_questions
      application_positions = e.application_questions.map { [_1.template_id, _1.position] }
      admin_positions = e.admin_questions.map { [_1.template_id, _1.position] }

      expect(application_positions).to eq [[schub.id, 1], [ga.id, 2]]
      expect(admin_positions).to eq [[vegi.id, 1]]
    end

    it "does not add question if template is default false" do
      Event::QuestionTemplate.update_all(default: false)
      e = Event.new(groups: [groups(:top_layer)])
      e.init_questions
      expect(e.application_questions.size).to eq(0)
    end
  end

  shared_examples "ordered questions" do |association, admin:|
    let(:event) { events(:top_event) }
    let(:admin_question) { admin }

    def create_question(text, position: nil)
      Event::Question.create!(question: text, position:, admin: admin_question, event:)
    end

    it "sorts by position" do
      create_question("C")
      create_question("B", position: 2)
      create_question("A", position: 1)
      expect(event.reload.public_send(association).map(&:question)).to eq %w[A B C]
    end

    it "sorts questions without position by id" do
      create_question("B")
      create_question("A")
      expect(event.reload.public_send(association).map(&:question)).to eq %w[B A]
    end

    it "sorts alphabetically when default_sort_alphabetically is set" do
      Event::Question.default_sort_alphabetically = true
      create_question("B")
      create_question("A")
      expect(event.reload.public_send(association).map(&:question)).to eq %w[A B]
    ensure
      Event::Question.default_sort_alphabetically = false
    end

    it "sorts by position, then alphabetically when default_sort_alphabetically is set" do
      Event::Question.default_sort_alphabetically = true
      create_question("D")
      create_question("C")
      create_question("A")
      create_question("B")
      create_question("E", position: 1)
      expect(event.reload.public_send(association).map(&:question)).to eq %w[E A B C D]
    ensure
      Event::Question.default_sort_alphabetically = false
    end
  end

  describe "admin_questions" do
    it_behaves_like "ordered questions", :admin_questions, admin: true
  end

  describe "application_questions" do
    it_behaves_like "ordered questions", :application_questions, admin: false
  end

  context "event_dates" do
    let(:e) { event }

    it "should update event_date's start_at time" do
      d = Time.zone.local(2012, 12, 12).to_date
      e.dates.create(label: "foo", start_at: d, finish_at: d)
      ed = e.dates.first
      e.update(
        dates_attributes: {
          "0" => {start_at_date: d, start_at_hour: 18, start_at_min: 10, id: ed.id}
        }
      )
      expect(e.dates.first.start_at).to eq(Time.zone.local(2012, 12, 12, 18, 10))
    end

    it "should update event_date's finish_at date" do
      d1 = Time.zone.local(2012, 12, 12).to_date
      d2 = Time.zone.local(2012, 12, 13).to_date
      e.dates.create(label: "foo", start_at: d1, finish_at: d1)
      ed = e.dates.first
      e.update(dates_attributes: {"0" => {finish_at_date: d2, id: ed.id}})
      expect(e.dates.first.finish_at).to eq(Time.zone.local(2012, 12, 13, 0, 0))
    end

    it "should not have changes when start_at did not change" do
      date_time = Time.zone.local(2026, 2, 17)
      date_record = e.dates.create!(start_at: date_time)

      expect(date_record).not_to receive(:start_at_will_change!)

      e.update(
        dates_attributes: {
          "0" => {
            id: date_record.id,
            start_at_date: date_time.to_s,
            start_at_hour: date_time.hour,
            start_at_min: date_time.min
          }
        }
      )
    end

    it "should set hour and minute to zero when nil is passed" do
      date_time = Time.zone.local(2026, 2, 17, 6, 7)
      date_record = e.dates.create!(start_at: date_time)

      e.update(
        dates_attributes: {
          "0" => {
            id: date_record.id,
            start_at_hour: nil,
            start_at_min: nil
          }
        }
      )

      expect(date_record.start_at.hour).to be_zero
      expect(date_record.start_at.min).to be_zero
    end
  end

  context "participation role labels" do
    let(:event) { events(:top_event) }
    let(:participation) { Fabricate(:event_participation, event: event) }

    it "should have 2 different labels" do
      Fabricate(Event::Role::Participant.name.to_sym,
        participation: participation, label: "Foolabel")
      Fabricate(Event::Role::Participant.name.to_sym,
        participation: participation, label: "Foolabel")
      Fabricate(Event::Role::Participant.name.to_sym,
        participation: participation, label: "Just label")
      event.reload

      expect(event.participation_role_labels.count).to eq 2
    end

    it "should have no labels" do
      Fabricate(Event::Role::Participant.name.to_sym,
        participation: Fabricate(:event_participation, event: event))
      Fabricate(Event::Role::Participant.name.to_sym, participation: participation)
      event.reload

      expect(event.participation_role_labels.count).to eq 0
    end
  end

  context "participant and application counts" do
    def create_participation(prio, attrs = {active: true})
      participation_attrs = (prio == :prio1) ? {event: event} : {event: another_event}
      application_attrs = (prio == :prio1) ? {priority_1: event} : {priority_1: another_event, priority_2: event} # rubocop:disable Layout/LineLength

      participation = Fabricate(:event_participation, participation_attrs.merge(attrs))
      participation.create_application!(application_attrs)
      Fabricate(event.participant_types.first.name.to_sym, participation: participation)
      participation.save!

      Event::ParticipantAssigner.new(event, participation).add_participant if attrs[:active]
      participation
    end

    def assert_counts(attrs)
      event.reload
      expect(event.participant_count).to eq attrs[:participant]
      expect(event.applicant_count).to eq attrs[:applicant]
    end

    context "for basic event" do
      let(:event) { events(:top_event) }

      it "should be zero if no participations/applications available" do
        expect(event.participations.count).to eq 0
        expect(
          Event::Application.where("priority_2_id = ? OR priority_3_id = ?", event.id, event.id)
        ).to be_empty

        assert_counts(participant: 0, applicant: 0)
      end

      it "should not count leaders" do
        leader = Fabricate(:event_participation, event: event, active: true)
        Fabricate(Event::Role::Leader.name.to_sym, participation: leader, label: "Foolabel")

        assert_counts(participant: 0, applicant: 0)
      end

      it "should count participations with multiple roles in regular event correctly" do
        p = Fabricate(:event_participation, event: event, active: true)

        Fabricate(Event::Role::Cook.name.to_sym, participation: p)
        assert_counts(participant: 0, applicant: 0)

        r = Fabricate(Event::Role::Participant.name.to_sym, participation: p)
        assert_counts(participant: 1, applicant: 1)

        r.destroy
        assert_counts(participant: 0, applicant: 0)
      end
    end

    context "for course" do
      let(:event) { events(:top_course) }
      let(:another_event) do
        Event::Course.create!(
          name: "Another",
          group_ids: event.group_ids,
          dates: event.dates,
          kind: event_kinds(:slk)
        )
      end

      it "should count participations with multiple roles in course correctly" do
        p = Fabricate(:event_participation,
          event: event,
          active: true,
          application: Fabricate(:event_application, priority_1: event))

        Fabricate(Event::Role::Cook.name.to_sym, participation: p)
        assert_counts(participant: 0, applicant: 0)

        Fabricate(Event::Course::Role::Participant.name.to_sym, participation: p)
        assert_counts(participant: 1, applicant: 1)

        # in courses, participant roles are removed like that
        Event::ParticipantAssigner.new(event, p).remove_participant
        assert_counts(participant: 0, applicant: 1)

        p.destroy!
        assert_counts(participant: 0, applicant: 0)
      end

      it "should count active prio 1 participations correctly" do
        p = create_participation(:prio1)
        assert_counts(participant: 1, applicant: 1)

        p.destroy!
        assert_counts(participant: 0, applicant: 0)
      end

      it "should count active prio 2 participations correctly" do
        create_participation(:prio2)
        assert_counts(participant: 1, applicant: 1)
      end

      it "should count pending prio 1 participations correctly" do
        create_participation(:prio1, active: false)
        assert_counts(participant: 0, applicant: 1)
      end

      it "should count pending prio 2 participations correctly" do
        create_participation(:prio2, active: false)
        assert_counts(participant: 0, applicant: 0)
      end

      it "should sum participations/applications correctly" do
        leader = Fabricate(:event_participation, event: event, active: true)
        Fabricate(Event::Role::Leader.name.to_sym, participation: leader, label: "Foolabel")

        create_participation(:prio1)
        create_participation(:prio2)
        create_participation(:prio1, active: false)
        create_participation(:prio2, active: false)

        assert_counts(participant: 2, applicant: 3)
      end
    end
  end

  context "#destroy" do
    it "destroys its associations as well" do
      event = events(:top_course)

      expect do
        event.destroy
      end.to change { Event.count }.by(-1)
        .and change { Event::Participation.count }.by(-1)
        .and change { Event::Role.count }.by(-1)
        .and change { Event::Date.count }.by(-1)
        .and change { Event::Question.count }.by(-3)
    end

    it "destroys guest-participants as well" do
      event = events(:top_event)

      expect do
        main = Fabricate(:event_participation, event: event)

        Fabricate(:event_participation, event: event,
          participant: Fabricate(:event_guest, main_applicant: main))
      end.to change { Event::Guest.count }.by(1)
        .and change { Event::Participation.count }.by(2)

      expect do
        event.destroy
      end.to change { Event::Participation.count }.by(-2)
        .and change { Event::Guest.count }.by(-1)
        .and not_change { Person.count }
    end
  end

  context "destroyed by associations" do
    let(:event) { events(:top_course) }

    it "nullifies contact on person destroy" do
      event.update(contact: people(:top_leader))
      event.contact.destroy

      expect(event.reload.contact_id).to be_nil
    end

    it "keeps destroyed kind" do
      event.kind.destroy
      event.reload

      expect(event.kind).to be_present
    end

    context "groups" do
      let(:group_one) { groups(:bottom_group_one_one) }
      let(:group_two) { groups(:bottom_group_one_two) }
      let(:event) { Fabricate(:event, groups: [group_one, group_two]) }

      it "keeps destroyed groups" do
        expect(event.groups.size).to eq(2)

        group_two.destroy
        expect(group_two).to be_deleted
        event.reload

        expect(event.groups.size).to eq(2)
      end
    end
  end

  context "contact attributes" do
    let(:event) { events(:top_course) }

    it "does not accept invalid person attributes" do
      event.update({required_contact_attrs: ["foobla"],
                     hidden_contact_attrs: ["foofofofo"]})

      expect(event.errors.full_messages.first)
        .to match(/'foobla' ist kein gültiges Personen-Attribut/)
      expect(event.errors.full_messages.second)
        .to match(/'foofofofo' ist kein gültiges Personen-Attribut/)
    end

    it "is not possible to set same attr as hidden and required" do
      event.update({required_contact_attrs: ["nickname"],
                     hidden_contact_attrs: ["nickname"]})

      expect(event.errors.full_messages.first)
        .to match(/'nickname' kann nicht als obligatorisch und 'nicht anzeigen' gesetzt werden/)
    end

    it "is not possible to set mandatory attr as hidden" do
      event.update({hidden_contact_attrs: ["email"]})

      expect(event.errors.full_messages.first)
        .to match(/'email' ist ein Pflichtfeld und kann nicht als optional oder 'nicht anzeigen' gesetzt werden/) # rubocop:disable Layout/LineLength
    end

    it "is not possible to set contact association as required" do
      event.update({required_contact_attrs: ["additional_emails"]})

      expect(event.errors.full_messages.first)
        .to match(/'additional_emails' ist kein gültiges Personen-Attribut/)
    end

    it "is possible to hide contact association" do
      event.update({hidden_contact_attrs: ["additional_emails"]})

      expect(event.reload.hidden_contact_attrs).to include("additional_emails")
    end

    # The disabled state cannot be tested here: possible_contact_attrs is built
    # once at class-load time. It is covered by a spec in the pfadi_de wagon,
    # which boots with the feature disabled.
    it "includes company_name when address.company is enabled" do
      expect(Event.possible_contact_attrs).to include(:company_name)
    end
  end

  context "notify_contact_on_participations" do
    let(:event) { events(:top_course) }

    before do
      event.update!(contact: people(:top_leader), notify_contact_on_participations: true)
    end

    it "is disabled when contact is removed" do
      event.update!(contact: nil)

      expect(event.notify_contact_on_participations).to be false
    end
  end

  context "#duplicate" do
    let(:event) { events(:top_event) }

    it "resets participant counts" do
      Fabricate(Event::Role::Leader.name,
        participation: Fabricate(:event_participation, event: event))
      Fabricate(Event::Role::Participant.name,
        participation: Fabricate(:event_participation, event: event))

      expect(event.participant_count).not_to eq(0)
      expect(event.teamer_count).not_to eq(0)

      d = event.duplicate
      expect(d.participant_count).to eq(0)
      expect(d.teamer_count).to eq(0)
      expect(d.applicant_count).to eq(0)
    end

    it "keeps empty questions if event did not have any" do
      event.questions.destroy_all

      d = event.duplicate
      expect(d.application_questions.size).to eq(0)
    end

    it "copies existing questions" do
      event.questions << Fabricate(:event_question)
      event.questions << Fabricate(:event_question, admin: true)
      d = event.duplicate

      expect do
        d.dates << Fabricate.build(:event_date, event: d)
        d.save!
      end.to change { Event::Question.count }.by(2)
    end

    it "copies question positions" do
      Fabricate(:event_question, event:, question: "Second", position: 2)
      Fabricate(:event_question, event:, question: "First", position: 1)
      Fabricate(:event_question, event:, question: "Admin", position: 1, admin: true)

      d = event.duplicate
      application_positions = d.application_questions.map { [_1.question, _1.position] }
      admin_positions = d.admin_questions.map { [_1.question, _1.position] }

      expect(application_positions).to eq [["First", 1], ["Second", 2]]
      expect(admin_positions).to eq [["Admin", 1]]
    end

    it "copies all groups" do
      event.groups << Fabricate(Group::TopGroup.name.to_sym,
        name: "CCC", parent: groups(:top_layer))

      d = event.duplicate
      expect(d.group_ids.size).to eq(2)
    end

    it "copies a configured question visibility instead of falling back to the default" do
      question = Fabricate(:event_question, event: event)
      question.update!(visible_role_types: [Event::Role::Cook.sti_name])

      d = event.duplicate

      duplicated = d.application_questions.detect { |q| q.question == question.question }
      expect(duplicated.visible_role_types).to eq [Event::Role::Cook.sti_name]
    end

    it "copies an explicitly empty question visibility instead of falling back to the default" do
      question = Fabricate(:event_question, event: event, admin: true)
      question.update!(visible_role_types: [])

      d = event.duplicate

      duplicated = d.admin_questions.detect { |q| q.question == question.question }
      expect(duplicated.visible_role_types).to eq []
    end

    it "resets template and inherit even when duplicating a template" do
      event.update!(template: true, inherit: true)

      d = event.duplicate
      expect(d.template).to eq false
      expect(d.inherit).to eq false
    end
  end

  context "templates" do
    let(:top_layer) { groups(:top_layer) }
    let(:template) { Fabricate.build(:event, groups: [top_layer], template: true) }

    it "does not require dates" do
      expect(template).to be_valid
    end

    it "is invalid on a non-layer group" do
      template.groups = [groups(:top_group)]
      expect(template).not_to be_valid
      expect(template.errors[:groups]).to be_present
    end

    it "is valid on a layer group" do
      expect(template.groups).to all(be_layer)
      expect(template).to be_valid
    end

    it "is excluded from the default scope" do
      template.save!
      expect(Event.all).not_to include(template)
    end

    it "is included in templates scope" do
      template.save!
      expect(Event.templates).to include(template)
    end

    it "templates scope excludes non template events" do
      expect(Event.templates).not_to include(event)
    end

    describe ".templates_in_hierarchy" do
      let(:bottom_group_one_one) { groups(:bottom_group_one_one) }

      it "includes a template defined directly on the given group" do
        template.save!
        expect(Event.templates_in_hierarchy([top_layer])).to include(template)
      end

      it "includes an inherited template from an ancestor layer" do
        template.update!(inherit: true)

        expect(Event.templates_in_hierarchy([bottom_group_one_one])).to include(template)
      end

      it "does not include non inheritable template from an ancestor layer" do
        template.update!(inherit: false)

        expect(Event.templates_in_hierarchy([bottom_group_one_one])).not_to include(template)
      end

      it "does not include inheritable template from another hierarchy tree" do
        other = Fabricate(:event, groups: [groups(:bottom_layer_two)], template: true, inherit: true)
        expect(Event.templates_in_hierarchy([bottom_group_one_one])).not_to include(other)
      end
    end

    describe ".applicable_templates" do
      it "filters by event type" do
        template.update!(inherit: true)
        course_template = Fabricate(:course, groups: [top_layer], template: true, inherit: true)

        expect(Event.applicable_templates(top_layer, event_type: "Event"))
          .to include(template)
        expect(Event.applicable_templates(top_layer, event_type: "Event"))
          .not_to include(course_template)
      end

      it "orders by name" do
        other = Fabricate(:event, groups: [top_layer], template: true, name: "Alpha")

        expect(Event.applicable_templates(top_layer, event_type: "Event"))
          .to eq [other, events(:template)]
      end
    end
  end

  context "group timestamps" do
    let(:group) { groups(:top_layer) }

    it "does not modify the group timestamps when creating an event" do
      expect do
        Event.new(name: "dummy",
          groups: [group],
          dates: [Event::Date.new(start_at: Time.zone.now)])
          .save!
      end.not_to(change { group.updated_at })
    end

    it "does not modify the updater id when creating an event" do
      expect do
        Event.new(name: "dummy",
          groups: [group],
          dates: [Event::Date.new(start_at: Time.zone.now)])
          .save!
      end.not_to(change { group.updater_id })
    end
  end

  context "globally visible" do
    subject do
      described_class.new(
        type: nil,
        groups: [groups(:bottom_layer_one)]
      ).tap do |event|
        event.dates.build(start_at: Time.zone.parse("2012-3-01"))
      end
    end

    it "is a flag on the event" do
      is_expected.to respond_to :globally_visible
      is_expected.to respond_to :globally_visible?
    end

    it "is a used attribute" do
      is_expected.to be_attr_used(:globally_visible)
    end

    context "has a default set by settings, which" do
      it "can be off by default" do
        expect(subject.read_attribute(:globally_visible)).to be_nil
        allow(Settings.event).to receive(:globally_visible_by_default).and_return(false)

        expect(subject.globally_visible).to be false
        is_expected.to_not be_globally_visible
      end

      it "can be on by default" do
        expect(subject.read_attribute(:globally_visible)).to be_nil
        allow(Settings.event).to receive(:globally_visible_by_default).and_return(true)

        expect(subject.globally_visible).to be true
        is_expected.to be_globally_visible
      end

      it "does not affect explicit true setting" do
        subject.globally_visible = true
        expect(subject.read_attribute(:globally_visible)).to be true
        allow(Settings.event).to receive(:globally_visible_by_default).and_return(false)

        expect(subject.globally_visible).to be true
        is_expected.to be_globally_visible
      end

      it "does not affect explicit false setting" do
        subject.globally_visible = false
        expect(subject.read_attribute(:globally_visible)).to be false
        allow(Settings.event).to receive(:globally_visible_by_default).and_return(true)

        expect(subject.globally_visible).to be false
        is_expected.to_not be_globally_visible
      end
    end
  end

  context "shared_access_token" do
    let(:token) { "p3UEhxgz4Qj1d3Q3qVfy" } # Devise.friendly_token

    it "is an attribute" do
      is_expected.to respond_to(:shared_access_token)
      is_expected.to respond_to(:shared_access_token)
    end

    it "can be checked" do
      subject.shared_access_token = token

      is_expected.to be_token_accessible(token)
    end

    it "is not token accessible if unset" do
      subject.shared_access_token = nil

      is_expected.to_not be_token_accessible(token)
    end

    it "is not token accessible if no token provided" do
      subject.shared_access_token = token

      is_expected.to_not be_token_accessible(nil)
    end

    it "is not token accessible if both values are nil" do
      subject.shared_access_token = nil

      is_expected.to_not be_token_accessible(nil)
    end

    it "is not token accessible if wrong token provided" do
      subject.shared_access_token = token.downcase

      is_expected.to_not be_token_accessible(token.succ.upcase)
    end

    it "is set upon validation if empty" do
      subject.shared_access_token = nil

      expect { subject.valid? }.to change(subject, :shared_access_token).from(nil)
    end

    it "is not overwritten if set" do
      subject.shared_access_token = token

      expect { subject.valid? }.to_not change(subject, :shared_access_token)
    end
  end

  context "role types" do
    around do |example|
      types = Event.role_types.clone
      example.run
      Event.role_types = types
    end

    it ".register_role_type" do
      role_type = Class.new(Event::Role)
      expect { Event.register_role_type(role_type) }.to change {
        Event.role_types.length
      }.by(1)
      expect(Event.role_types).to include(role_type)

      # should not raise, two wagons might register the same role
      Event.register_role_type(role_type)

      other = Class.new
      expect { Event.register_role_type(other) }.to raise_error(ArgumentError)
    end

    it ".disable_role_type" do
      role_type = Event.role_types.first
      expect { Event.disable_role_type(role_type) }.to change {
        Event.role_types.length
      }.by(-1)
      expect(Event.role_types).not_to include(role_type)

      # should not raise, two wagons might disable the same role
      Event.disable_role_type(role_type)

      other = Class.new
      expect { Event.register_role_type(other) }.to raise_error(ArgumentError)
    end
  end

  context "paper trails", versioning: true do
    before do
      event.save! # make sure visible_contact_attributes are not serialized and set on the first update
      PaperTrail::Version.destroy_all
    end

    it "sets main to event on create" do
      expect do
        Event.create!(groups: [groups(:top_layer)], name: "super cool event",
          dates: [Event::Date.new(start_at: 1.week.from_now)])
      end.to change { PaperTrail::Version.count }.by(3) # creates version for event date and event name translation

      version = PaperTrail::Version.where(item_type: Event.sti_name).order(:created_at, :id).last
      expect(version.event).to eq("create")
      expect(version.main).to eq(Event.last)
    end

    it "sets main to event on update" do
      expect do
        event.update!(name: "this name is different than the first one...")
      end.to change { PaperTrail::Version.count }.by(1)

      version = PaperTrail::Version.order(:created_at, :id).last
      expect(version.event).to eq("update")
      expect(version.main).to eq(event)
    end
  end

  context "dates" do
    before do
      event.dates.destroy_all
      event.dates.create!(start_at: Time.zone.local(2000, 1, 1), finish_at: Time.zone.local(2000, 2, 1))
      event.dates.create!(start_at: Time.zone.local(2000, 5, 1), finish_at: Time.zone.local(2000, 6, 1))
      event.dates.create!(start_at: Time.zone.local(2000, 9, 1), finish_at: Time.zone.local(2000, 11, 1))
    end

    context "#start_at" do
      it "returns earliest start_at from all event dates" do
        expect(event.start_at).to eq Time.zone.local(2000, 1, 1)
      end

      it "returns earliest start_at from all event dates with overlapping dates" do
        event.dates.create!(start_at: Time.zone.local(1999, 3, 1), finish_at: Time.zone.local(2000, 6, 1))
        expect(event.start_at).to eq Time.zone.local(1999, 3, 1)
      end
    end

    context "#finish_at" do
      it "returns latest finish_at from all event dates" do
        expect(event.finish_at).to eq Time.zone.local(2000, 11, 1)
      end

      it "returns latest finish_at from all event dates with overlapping dates" do
        event.dates.create!(start_at: Time.zone.local(2000, 3, 1), finish_at: Time.zone.local(2002, 1, 1))
        expect(event.finish_at).to eq Time.zone.local(2002, 1, 1)
      end

      it "returns latest start_at from all event dates when latest start_at is after latest finish_at" do
        event.dates.create!(start_at: Time.zone.local(2001, 3, 1))
        expect(event.finish_at).to eq Time.zone.local(2001, 3, 1)
      end
    end
  end

  describe "#plain_text_description" do
    it "returns the plain text version of the description" do
      event.update(description: "Description:<h1>Header</h1><strong>Bold</strong> <em>Italic</em>")
      expect(event.plain_text_description).to eq("Description:Header\n\nBold Italic")
    end

    it "is nil without description" do
      event.update!(description: nil)
      expect(event.plain_text_description).to be_nil
    end
  end

  describe "#description" do
    let(:event) { events(:top_event) }

    it "is stored on update" do
      event.update!(description: "<div>Neu</div>")
      expect(event.reload.plain_text_description).to eq "Neu"
    end

    it "stores no rich text on update without description" do
      expect { event.update!(name: "Neuer Name") }.not_to change { ActionText::RichText.count }
    end

    it "stores no rich text on create without description" do
      expect { Fabricate(:event, description: nil) }.not_to change { ActionText::RichText.count }
    end
  end

  def set_start_finish(event, start_at)
    start_at = Time.zone.parse(start_at)
    event.dates.create!(start_at: start_at, finish_at: start_at + 5.days)
  end
end
