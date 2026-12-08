#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Export::Tabular::Events::Row do
  let(:max_dates) { 3 }
  let(:contactable_keys) { [:name, :address, :zip_code, :town, :email, :phone_numbers] }
  let(:person) { Fabricate(:person_with_address_and_phone) }
  let(:course) do
    Fabricate(:course, state: "some state", groups: [groups(:top_group)],
      description: "some description", number: 123, location: "somewhere")
  end

  let(:row) { Export::Tabular::Events::Row.new(course) }

  subject { row }

  shared_context "contactable" do
    def value(key)
      row.fetch(:"#{prefix}_#{key}")
    end

    describe "without value" do
      specify "keys" do
        contactable_keys.each { |key| expect(value(key)).to be_nil }
      end
    end
  end

  shared_examples_for "contactable with value" do
    specify "values" do
      expect(value(:name)).to eq contactable.to_s
      expect(value(:email)).to eq contactable.email
      expect(value(:address)).to eq contactable.address
      expect(value(:zip_code)).to eq contactable.zip_code
      expect(value(:town)).to eq contactable.town
      expect(value(:phone_numbers)).to eq contactable.phone_numbers.map(&:to_s).join(", ")
    end
  end

  context "event attributes" do
    it { expect(row.fetch(:kind)).to eq "Scharleiterkurs" }
    it { expect(row.fetch(:state)).to eq "some state" }
    it { expect(row.fetch(:number)).to eq "123" }
    it { expect(row.fetch(:location)).to eq "somewhere" }
    it { expect(row.fetch(:plain_text_description)).to eq "some description" }
    it { expect(row.fetch(:group_names)).to eq "TopGroup" }

    context "with formatted description" do
      before { course.update!(description: "<div>Erste <strong>Zeile</strong><br>Zweite Zeile</div>") }

      it { expect(row.fetch(:plain_text_description)).to eq "Erste Zeile\nZweite Zeile" }
    end
  end

  context "contact person" do
    include_context "contactable"

    let(:prefix) { :contact }

    context "with contact" do
      let(:contactable) { person }

      before { course.contact = person }

      it_should_behave_like "contactable with value"
    end
  end

  context "leader" do
    include_context "contactable"

    let(:prefix) { :leader }

    context "with leader" do
      let(:participation) { Fabricate(:event_participation, event: course) }
      let!(:contactable) { Fabricate(Event::Role::Leader.name.to_sym, participation: participation).person }

      it_should_behave_like "contactable with value"
    end
  end

  context "dates" do
    let(:start_at) { Time.zone.local(2013, 6, 9, 8, 30) }
    let(:finish_at) { Time.zone.local(2013, 6, 12, 17, 15) }
    let(:date) { Fabricate(:event_date, event: course, start_at: start_at, finish_at: finish_at) }

    before { allow(course).to receive_messages(dates: [date]) }

    it { expect(row.fetch(:date_0_label)).to eq "Hauptanlass" }
    it { expect(row.fetch(:date_0_duration)).to eq "So 09.06.2013 08:30 - Mi 12.06.2013 17:15" }
    it { expect(row.fetch(:date_0_start_at)).to eq "09.06.2013 08:30" }
    it { expect(row.fetch(:date_0_finish_at)).to eq "12.06.2013 17:15" }

    context "for xlsx" do
      let(:row) { Export::Tabular::Events::Row.new(course, :xlsx) }

      it "keeps start and finish as times" do
        expect(row.fetch(:date_0_start_at)).to eq start_at
        expect(row.fetch(:date_0_finish_at)).to eq finish_at
      end
    end

    context "at midnight" do
      let(:start_at) { Time.zone.local(2013, 6, 9) }
      let(:finish_at) { Time.zone.local(2013, 6, 12) }

      it "includes the time" do
        expect(row.fetch(:date_0_start_at)).to eq "09.06.2013 00:00"
        expect(row.fetch(:date_0_finish_at)).to eq "12.06.2013 00:00"
      end

      context "for xlsx" do
        let(:row) { Export::Tabular::Events::Row.new(course, :xlsx) }

        it "keeps start and finish as times" do
          expect(row.fetch(:date_0_start_at)).to eq start_at
          expect(row.fetch(:date_0_finish_at)).to eq finish_at
        end
      end
    end

    it "is empty without finish" do
      date.finish_at = nil
      expect(row.fetch(:date_0_finish_at)).to be_nil
    end

    it "has keys for two more dates" do
      expect(row.fetch(:date_1_label)).to eq nil
      expect(row.fetch(:date_2_label)).to eq nil
    end
  end
end
