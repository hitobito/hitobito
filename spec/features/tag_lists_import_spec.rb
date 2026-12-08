# frozen_string_literal: true

#  Copyright (c) 2026, Schweizer Alpen-Club. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe "Tag lists import", js: true do
  let(:group) { groups(:bottom_layer_one) }

  before { sign_in(Fabricate(Group::BottomLayer::Leader.sti_name, group: group).person) }

  it "adds tags to people from pasted id list" do
    members = Fabricate.times(2, Group::BottomLayer::Member.sti_name, group: group).map(&:person)
    outsider = Fabricate(Group::BottomLayer::Member.sti_name,
      group: groups(:bottom_layer_two)).person

    visit group_people_path(group)
    click_link("Tags hinzufügen")

    fill_in("tags", with: "CSS_Versand_2026")
    fill_in("import_ids", with: "#{members.first.id}\n#{members.second.id}; #{outsider.id}")
    click_button("Tags erstellen")

    expect(page).to have_content("Tags auf 2 Personen werden im Hintergrund erstellt")
    expect(page).to have_content("Folgende Personennummern wurden nicht gefunden oder du hast keine " \
      "entsprechenden Berechtigungen: #{outsider.id}")

    Delayed::Worker.new.work_off
    expect(members.map { |person| person.reload.tag_list }).to all(eq(["CSS_Versand_2026"]))
    expect(outsider.reload.tag_list).to be_empty
  end

  it "hides button if feature is disabled" do
    allow(FeatureGate).to receive(:enabled?).and_call_original
    allow(FeatureGate).to receive(:enabled?).with("people.add_tags_by_person_ids").and_return(false)
    visit group_people_path(group)

    expect(page).to have_css("#main")
    expect(page).not_to have_link("Tags hinzufügen")
  end

  it "hides button on non-layer group" do
    visit group_people_path(groups(:bottom_group_one_one))

    expect(page).to have_css("#main")
    expect(page).not_to have_link("Tags hinzufügen")
  end

  it "hides button without import_person_tags permission" do
    sign_in(people(:bottom_member))
    visit group_people_path(group)

    expect(page).to have_css("#main")
    expect(page).not_to have_link("Tags hinzufügen")
  end
end
