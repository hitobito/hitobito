# frozen_string_literal: true

#  Copyright (c) 2020-2026, Die Mitte. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Export::Pdf::Messages::Letter do
  include Households::SpecHelper

  let(:letter) do
    Message::Letter.create!(mailing_list: list,
      body: messages(:letter).body,
      subject: "Information")
  end
  let(:options) { {} }
  let(:layer) { groups(:bottom_layer_one) }
  let(:group) { groups(:bottom_group_one_one) }
  let(:list) { Fabricate(:mailing_list, group: group) }
  let(:analyzer) { PDF::Inspector::Text.analyze(subject.render) }

  subject { described_class.new(letter, options) }

  before do
    people(:top_leader).update!(street: "Funkystreet", housenumber: "42", zip_code: "4242")
  end

  it "sanitizes filename" do
    letter.subject = "Liebe Mitglieder"
    expect(subject.filename).to eq "liebe_mitglieder.pdf"
  end

  it "prepends arguments passed" do
    letter.subject = "Liebe Mitglieder"
    expect(subject.filename(:preview)).to eq "preview-liebe_mitglieder.pdf"
  end

  context "text" do
    context "single recipient" do
      before do
        people(:top_leader).update!(street: "Funkystreet", housenumber: "42", zip_code: "4242")
        Subscription.create!(mailing_list: list,
          subscriber: group,
          role_types: [Group::BottomGroup::Member])
        Fabricate(Group::BottomGroup::Member.name, group: group, person: people(:bottom_member))
        Messages::LetterDispatch.new(letter).run
      end

      it "renders text at positions without sender address" do
        expect(text_with_position).to match_array [
          [71, 654, "Bottom Member"],
          [71, 644, "Greatstreet 345"],
          [71, 634, "3456 Greattown"],
          [71, 531, "Information"],
          [71, 502, "Hallo"],
          [71, 483, "Wir laden "],
          [111, 483, "dich"],
          [130, 483, " ein! "],
          [71, 463, "Bis bald"]
        ]
      end

      it "renders text at positions with group sender address" do
        letter.update!(pp_post: "Group 11, Lakeview 42, 4242 Wanaka")
        expect(text_with_position).to match_array [
          [71, 671, "Group 11, Lakeview 42, 4242 Wanaka"],
          [71, 654, "Bottom Member"],
          [71, 644, "Greatstreet 345"],
          [71, 634, "3456 Greattown"],
          [71, 531, "Information"],
          [71, 502, "Hallo"],
          [71, 483, "Wir laden "],
          [111, 483, "dich"],
          [130, 483, " ein! "],
          [71, 463, "Bis bald"]
        ]
      end

      it "renders example letter" do
        options[:debug] = true
        group.letter_logo.attach(
          io: File.open("spec/fixtures/files/images/logo.png"),
          filename: "logo.png"
        )
        letter.update!(group: groups(:top_group))
        layer.update!(street: "Lakeview", housenumber: "42", zip_code: "4242", town: "Bern")
        IO.binwrite("/tmp/file.pdf", subject.render)
      end
    end

    context "multiple recipients" do
      it "renders pages ordered by recipient last_name" do
        Subscription.create!(mailing_list: list,
          subscriber: group,
          role_types: [Group::BottomGroup::Member])
        Fabricate(Group::BottomGroup::Member.name, group: group, person: people(:bottom_member))
        Fabricate(Group::BottomGroup::Member.name, group: group, person: people(:top_leader))

        Messages::LetterDispatch.new(letter).run
        analyzer = PDF::Inspector::Text.analyze(described_class.new(letter, options).render)

        expect(text_with_position(analyzer)).to match_array [
          [71, 654, "Top Leader"],
          [71, 644, "Funkystreet 42"],
          [71, 634, "4242 Greattown"],
          [71, 531, "Information"],
          [71, 502, "Hallo"],
          [71, 483, "Wir laden "],
          [111, 483, "dich"],
          [130, 483, " ein! "],
          [71, 463, "Bis bald"],
          [71, 654, "Bottom Member"],
          [71, 644, "Greatstreet 345"],
          [71, 634, "3456 Greattown"],
          [71, 531, "Information"],
          [71, 502, "Hallo"],
          [71, 483, "Wir laden "],
          [111, 483, "dich"],
          [130, 483, " ein! "],
          [71, 463, "Bis bald"]
        ]

        people(:bottom_member).update!(last_name: "First")

        letter2 = Message::Letter.create!(mailing_list: list,
          body: messages(:letter).body,
          subject: "Information")
        Messages::LetterDispatch.new(letter2).run
        analyzer = PDF::Inspector::Text.analyze(described_class.new(letter2, options).render)

        expect(text_with_position(analyzer)).to match_array [
          [71, 654, "Bottom First"],
          [71, 644, "Greatstreet 345"],
          [71, 634, "3456 Greattown"],
          [71, 531, "Information"],
          [71, 502, "Hallo"],
          [71, 483, "Wir laden "],
          [111, 483, "dich"],
          [130, 483, " ein! "],
          [71, 463, "Bis bald"],
          [71, 654, "Top Leader"],
          [71, 644, "Funkystreet 42"],
          [71, 634, "4242 Greattown"],
          [71, 531, "Information"],
          [71, 502, "Hallo"],
          [71, 483, "Wir laden "],
          [111, 483, "dich"],
          [130, 483, " ein! "],
          [71, 463, "Bis bald"]
        ]
      end
    end

    context "stamping" do
      let(:stamps) { subject.pdf.instance_variable_get(:@stamp_dictionary_registry) }

      before do
        Subscription.create!(mailing_list: list,
          subscriber: group,
          role_types: [Group::BottomGroup::Member])
        Fabricate(Group::BottomGroup::Member.name, group: group, person: people(:bottom_member))
        Fabricate(Group::BottomGroup::Member.name, group: group, person: people(:top_leader))
        Messages::LetterDispatch.new(letter).run
      end

      it "renders addresses and content" do
        expect(text_with_position).to eq [
          [71, 654, "Top Leader"],
          [71, 644, "Funkystreet 42"],
          [71, 634, "4242 Greattown"],
          [71, 531, "Information"],
          [71, 502, "Hallo"],
          [71, 483, "Wir laden "],
          [111, 483, "dich"],
          [130, 483, " ein! "],
          [71, 463, "Bis bald"],
          [71, 654, "Bottom Member"],
          [71, 644, "Greatstreet 345"],
          [71, 634, "3456 Greattown"],
          [71, 531, "Information"],
          [71, 502, "Hallo"],
          [71, 483, "Wir laden "],
          [111, 483, "dich"],
          [130, 483, " ein! "],
          [71, 463, "Bis bald"]
        ]
        expect(stamps).to be_nil
      end

      it "renders only addresses has stamps" do
        options[:stamped] = true
        expect(text_with_position).to match_array [
          [71, 654, "Top Leader"],
          [71, 644, "Funkystreet 42"],
          [71, 634, "4242 Greattown"],
          [71, 654, "Bottom Member"],
          [71, 644, "Greatstreet 345"],
          [71, 634, "3456 Greattown"]
        ]
        expect(stamps.keys).to eq [:render_logo_right, :render_shipping_info_block, :render_subject,
          :render_content]
      end

      it "renders addresses below shipping info at same position on every page" do
        letter.update!(pp_post: "Group 11, Lakeview 42, 4242 Wanaka")
        options[:stamped] = true
        expect(text_with_position).to eq [
          [71, 654, "Top Leader"],
          [71, 644, "Funkystreet 42"],
          [71, 634, "4242 Greattown"],
          [71, 654, "Bottom Member"],
          [71, 644, "Greatstreet 345"],
          [71, 634, "3456 Greattown"]
        ]
      end

      it "falls back to normal rendering if stamping fails because content is to big" do
        letter.body = Faker::Lorem.paragraphs(number: 100)
        options[:stamped] = true
        expect(text_with_position).to be_present
        expect(stamps).to be_nil
      end
    end
  end

  context "when passing job in options" do
    let(:job) do
      job = Test::SuccessfulObservableJob.new
      job.enqueue!
      job
    end

    before do
      allow(Auth).to receive(:current_person).and_return(people(:top_leader))

      Subscription.create!(mailing_list: list,
        subscriber: group,
        role_types: [Group::BottomGroup::Member])
      Fabricate(Group::BottomGroup::Member.name, group: group, person: people(:bottom_member))
    end

    it "should report progress with one recipient" do
      Messages::LetterDispatch.new(letter).run

      expect(job.job_observation).to receive(:report_progress!).once

      described_class.new(letter, {job:}).render
    end

    it "should report progress with multiple recipients" do
      Fabricate(Group::BottomGroup::Member.name, group: group, person: people(:top_leader))
      Messages::LetterDispatch.new(letter).run

      expect(job.job_observation).to receive(:report_progress!).twice

      described_class.new(letter, {job:}).render
    end
  end

  context "household addresses" do
    let(:housemate1) do
      Fabricate(:person_with_address, first_name: "Anton", last_name: "Abraham", country: "DE", zip_code: "12345")
    end

    let(:housemate2) do
      Fabricate(:person_with_address, first_name: "Zora", last_name: "Zaugg", country: "DE", zip_code: "12345")
    end
    let(:other_housemate) do
      Fabricate(:person_with_address, first_name: "Altra", last_name: "Mates", country: "DE", zip_code: "12345")
    end

    before do
      Subscription.create!(mailing_list: list,
        subscriber: group,
        role_types: [Group::BottomGroup::Member])
      Fabricate(Group::BottomGroup::Member.name, group: group, person: housemate1)
      Fabricate(Group::BottomGroup::Member.name, group: group, person: housemate2)
      Fabricate(Group::BottomGroup::Member.name, group: group, person: people(:bottom_member))
      Fabricate(Group::BottomGroup::Member.name, group: group, person: people(:top_leader))

      letter.update!(send_to_households: true)
    end

    it "creates only one letter per household" do
      create_household(housemate1, housemate2)
      Messages::LetterDispatch.new(letter).run

      expect(text_with_position).to match_array [
        [71, 654, "Anton Abraham, Zora Zaugg"],
        [71, 644, housemate1.address],
        [71, 634, "#{housemate1.zip_code} #{housemate1.town}"],
        [71, 625, Country.new(housemate1.country).postal_name],
        [71, 531, "Information"],
        [71, 502, "Hallo"],
        [71, 483, "Wir laden "],
        [111, 483, "dich"],
        [130, 483, " ein! "],
        [71, 463, "Bis bald"],
        [71, 654, "Bottom Member"],
        [71, 644, "Greatstreet 345"],
        [71, 634, "3456 Greattown"],
        [71, 531, "Information"],
        [71, 502, "Hallo"],
        [71, 483, "Wir laden "],
        [111, 483, "dich"],
        [130, 483, " ein! "],
        [71, 463, "Bis bald"],
        [71, 654, "Top Leader"],
        [71, 644, "Funkystreet 42"],
        [71, 634, "4242 Greattown"],
        [71, 531, "Information"],
        [71, 502, "Hallo"],
        [71, 483, "Wir laden "],
        [111, 483, "dich"],
        [130, 483, " ein! "],
        [71, 463, "Bis bald"]
      ]
    end

    it "adds all household peoples names to address and sorts them alphabetically" do
      Fabricate(Group::BottomGroup::Member.name, group: group, person: other_housemate)
      create_household(people(:bottom_member), housemate1, housemate2, other_housemate,
        people(:top_leader))

      letter.message_recipients.destroy_all
      Messages::LetterDispatch.new(letter).run

      expect(letter.message_recipients.reload.pluck(:address)).to include(
        "Anton Abraham, Top Leader, Altra Mates, Bottom Member, Zora Zaugg\n" \
        "Greatstreet 345\n3456 Greattown"
      )
      expect(text_with_position).to match_array [
        [71, 654, "Anton Abraham, Top Leader, Altra Mates"],
        [71, 644, "Greatstreet 345"],
        [71, 634, "3456 Greattown"],
        [71, 531, "Information"],
        [71, 502, "Hallo"],
        [71, 483, "Wir laden "],
        [111, 483, "dich"],
        [130, 483, " ein! "],
        [71, 463, "Bis bald"]
      ]
    end
  end

  context "preview" do
    let(:analyzer) { PDF::Inspector::Text.analyze(subject.render_preview) }

    before do
      Subscription.create!(mailing_list: list,
        subscriber: group,
        role_types: [Group::BottomGroup::Member])
      Fabricate(Group::BottomGroup::Member.name, group: group, person: people(:bottom_member))
    end

    it "creates preview without persisted message recipients" do
      expect(text_with_position).to match_array [
        [71, 654, "Bottom Member"],
        [71, 644, "Greatstreet 345"],
        [71, 634, "3456 Greattown"],
        [71, 531, "Information"],
        [71, 502, "Hallo"],
        [71, 483, "Wir laden "],
        [111, 483, "dich"],
        [130, 483, " ein! "],
        [71, 463, "Bis bald"]
      ]
      expect(letter.message_recipients.reload.count).to eq(0)
    end

    context "household addresses" do
      let(:housemate1) do
        Fabricate(:person_with_address, first_name: "Anton", last_name: "Abraham", country: "AU", zip_code: "7151")
      end
      let(:housemate2) do
        Fabricate(:person_with_address, first_name: "Zora", last_name: "Zaugg", country: "AU", zip_code: "7151")
      end
      let(:housemate3) do
        Fabricate(:person_with_address, first_name: "Bettina", last_name: "Büttel", country: "AU", zip_code: "7151")
      end
      let(:housemate4) do
        Fabricate(:person_with_address, first_name: "Carlo", last_name: "Colorado", country: "AU", zip_code: "7151")
      end
      let(:other_housemate) do
        Fabricate(:person_with_address, first_name: "Altra", last_name: "Mates", country: "AU", zip_code: "7151")
      end
      let(:top_leader) { people(:top_leader) }
      let(:bottom_member) { people(:bottom_member) }
      let(:single_person) do
        Fabricate(:person_with_address, first_name: "Dominik", last_name: "Dachs", country: "DE", zip_code: "67253")
      end

      before do
        Subscription.create!(mailing_list: list,
          subscriber: group,
          role_types: [Group::BottomGroup::Member])
        Fabricate(Group::BottomGroup::Member.name, group: group, person: housemate1)
        Fabricate(Group::BottomGroup::Member.name, group: group, person: housemate2)
        Fabricate(Group::BottomGroup::Member.name, group: group, person: housemate3)
        Fabricate(Group::BottomGroup::Member.name, group: group, person: housemate4)
        Fabricate(Group::BottomGroup::Member.name, group: group, person: top_leader)
        Fabricate(Group::BottomGroup::Member.name, group: group, person: bottom_member)
        Fabricate(Group::BottomGroup::Member.name, group: group, person: single_person)

        letter.update!(send_to_households: true, body: "Hallo", subject: "Brief")
      end

      it "creates preview with half normal half household recipients" do
        create_household(housemate1, housemate2)
        create_household(housemate3, housemate4)
        create_household(other_housemate, people(:top_leader))
        expect(text_with_position).to match_array [
          [71, 654, "Anton Abraham, Zora Zaugg"],
          [71, 644, housemate1.address],
          [71, 634, "#{housemate1.zip_code} #{housemate1.town}"],
          [71, 625, Country.new(housemate1.country).postal_name],
          [71, 531, "Brief"],
          [71, 502, "Hallo"],
          [71, 654, "Bettina Büttel, Carlo Colorado"],
          [71, 644, housemate3.address],
          [71, 634, "#{housemate3.zip_code} #{housemate3.town}"],
          [71, 625, Country.new(housemate3.country).postal_name],
          [71, 531, "Brief"],
          [71, 502, "Hallo"],
          [71, 654, "Bottom Member"],
          [71, 644, bottom_member.address],
          [71, 634, "#{bottom_member.zip_code} #{bottom_member.town}"],
          [71, 531, "Brief"],
          [71, 502, "Hallo"],
          [71, 654, "Dominik Dachs"],
          [71, 644, single_person.address],
          [71, 634, "#{single_person.zip_code} #{single_person.town}"],
          [71, 625, Country.new(single_person.country).postal_name],
          [71, 531, "Brief"],
          [71, 502, "Hallo"]
        ]
      end

      it "includes all housemates even when underlying people scope is limited for previewing" do
        create_household(housemate1, housemate2, housemate3, housemate4)
        create_household(people(:top_leader), other_housemate)

        expect(text_with_position).to match_array [
          [71, 654, "Anton Abraham, Bettina Büttel, Carlo Col"],
          [71, 644, housemate1.address],
          [71, 634, "#{housemate1.zip_code} #{housemate1.town}"],
          [71, 625, Country.new(housemate1.country).postal_name],
          [71, 531, "Brief"],
          [71, 502, "Hallo"],
          [71, 654, "Bottom Member"],
          [71, 644, bottom_member.address],
          [71, 634, "#{bottom_member.zip_code} #{bottom_member.town}"],
          [71, 531, "Brief"],
          [71, 502, "Hallo"],
          [71, 654, "Top Leader"],
          [71, 644, top_leader.address],
          [71, 634, "#{top_leader.zip_code} #{top_leader.town}"],
          [71, 531, "Brief"],
          [71, 502, "Hallo"],
          [71, 654, "Dominik Dachs"],
          [71, 644, single_person.address],
          [71, 634, "#{single_person.zip_code} #{single_person.town}"],
          [71, 625, Country.new(single_person.country).postal_name],
          [71, 531, "Brief"],
          [71, 502, "Hallo"]
        ]
      end
    end
  end

  private

  def text_with_position(a = analyzer)
    a.positions.each_with_index.collect do |p, i|
      p.collect(&:round) + [a.show_text[i]]
    end
  end
end
