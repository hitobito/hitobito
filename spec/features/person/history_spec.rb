# frozen_string_literal: true

#  Copyright (c) 2023-2026, Schweizer Alpen-Club. This file is part of
#  hitobito_sac_cas and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito

require "spec_helper"

describe :person_history, js: true do
  context "admin" do
    let(:role) { roles(:top_leader) }
    let(:person) { role.person }
    let(:group) { role.group }

    before { sign_in(person) }

    context "termination links" do
      it "is not visible for role with terminatable?=false" do
        allow_any_instance_of(Role).to receive(:terminatable?).and_return(false)

        visit history_group_person_path(group_id: role.group_id, id: person.id)

        expect(page).to have_no_link(nil,
          href: new_group_role_termination_path(role.group_id, role.id))
      end

      it "is visible for role with terminatable?=true" do
        allow_any_instance_of(Role).to receive(:terminatable?).and_return(true)

        visit history_group_person_path(group_id: role.group_id, id: person.id)

        expect(page).to have_link("Austritt",
          href: new_group_role_termination_path(role.group_id, role.id))
      end
    end

    context "sections" do
      before do
        Fabricate(Group::TopGroup::Member.name.to_sym, group: role.group, person: person,
          start_on: 3.years.ago, end_on: 2.years.ago)
        visit history_group_person_path(group_id: role.group_id, id: person.id)
      end

      it "toggles each section independently by clicking its title" do
        active = find("section#roles")
        inactive = find("section#inactive_roles")
        expect(active).to have_css("button[aria-expanded='true']", text: "Rollen")
        expect(active).to have_css("td", text: role.group.name)

        active.click_button("Rollen")
        expect(active).to have_css("button.collapsed[aria-expanded='false']", text: "Rollen")
        expect(active).to have_css(".collapse:not(.show)", visible: :hidden)
        expect(active).to have_no_css("td")
        expect(inactive).to have_css("td")

        active.click_button("Rollen")
        expect(active).to have_css("button[aria-expanded='true']", text: "Rollen")
        expect(active).to have_css("td", text: role.group.name)
      end
    end

    context "roles" do
      it "can edit a inactive role" do
        inactive_role = Fabricate(Group::TopGroup::Member.name.to_sym, group: group, person: person,
          start_on: 3.years.ago, end_on: 2.years.ago)
        visit history_group_person_path(group_id: group.id, id: person.id)
        role_html = find("tr", id: "role_#{inactive_role.id}")

        role_html.click_link(title: "Bearbeiten")

        expect(page).to have_current_path(edit_group_role_path(group.id, inactive_role.id,
          return_url: history_group_person_path(group.id, person.id)))
      end

      it "can edit a active role" do
        visit history_group_person_path(group_id: group.id, id: person.id)
        role_html = find("tr", id: "role_#{role.id}")

        role_html.click_link(title: "Bearbeiten")

        expect(page).to have_current_path(edit_group_role_path(group.id, role.id,
          return_url: history_group_person_path(group.id, person.id)))
      end

      it "can edit a role from future" do
        future_role = Fabricate(Group::TopGroup::Member.name.to_sym, group: group, person: person,
          start_on: 3.years.from_now)
        visit history_group_person_path(group_id: group.id, id: person.id)
        role_html = find("tr", id: "role_#{future_role.id}")

        role_html.click_link(title: "Bearbeiten")

        expect(page).to have_current_path(edit_group_role_path(group.id, future_role.id,
          return_url: history_group_person_path(group.id, person.id)))
      end

      it "can hard delete an ended role" do
        ended_role = Fabricate(Group::TopGroup::Member.name.to_sym, group: group, person: person,
          start_on: 3.years.ago, end_on: 2.years.ago)
        visit history_group_person_path(group_id: group.id, id: person.id)

        page.accept_confirm(/endgültig gelöscht/) do
          find("tr#role_#{ended_role.id}").click_link(title: "Endgültig löschen")
        end

        expect(page).to have_content "wurde endgültig gelöscht."
        expect(page).to have_current_path(history_group_person_path(group_id: group.id, id: person.id))
        expect(page).to have_no_css("tr#role_#{ended_role.id}")
      end

      it "returns to history after extending an ended role" do
        ended_role = Fabricate(Group::TopGroup::Member.name.to_sym, group: group, person: person,
          start_on: 3.years.ago, end_on: 2.years.ago)
        visit history_group_person_path(group_id: group.id, id: person.id)
        find("tr#role_#{ended_role.id}").click_link(title: "Bearbeiten")

        fill_in "Bis", with: I18n.l(1.year.from_now.to_date)
        first("h1").click
        first(:button, "Speichern").click

        expect(page).to have_current_path(history_group_person_path(group_id: group.id, id: person.id))
        expect(page).to have_css("section#roles tr#role_#{ended_role.id}")
      end

      it "can end a active role" do
        active_role = Fabricate(Group::TopGroup::Member.name.to_sym, group: group, person: person,
          start_on: 1.month.ago)
        visit history_group_person_path(group_id: group.id, id: person.id)
        role_html = find("tr", id: "role_#{active_role.id}")

        page.accept_confirm("Willst du diese Rolle wirklich beenden?") do
          role_html.click_link(title: "Beenden")
        end

        expect(page).to have_current_path(history_group_person_path(group_id: group.id, id: person.id))
        expect(page).to have_content "wurde erfolgreich gelöscht."
      end

      it "can delete a role from future" do
        future_role = Fabricate(Group::TopGroup::Member.name.to_sym, group: group, person: person,
          start_on: 1.month.from_now)
        visit history_group_person_path(group_id: group.id, id: person.id)
        role_html = find("tr", id: "role_#{future_role.id}")

        page.accept_confirm("Wollen Sie diesen Eintrag wirklich löschen?") do
          role_html.click_link(title: "Löschen")
        end

        expect(page).to have_current_path(history_group_person_path(group_id: group.id, id: person.id))
        expect(page).to have_content "wurde erfolgreich gelöscht."
      end
    end
  end

  context "user" do
    let(:role) { roles(:bottom_member) }
    let(:person) { role.person }
    let(:group) { role.group }

    before { sign_in(person) }

    context "roles" do
      it "can not edit a role" do
        visit history_group_person_path(group_id: group.id, id: person.id)
        role_html = find("tr", id: "role_#{role.id}")

        expect(role_html).to have_no_link(title: "Bearbeiten")
      end

      it "can not end a role" do
        visit history_group_person_path(group_id: group.id, id: person.id)
        role_html = find("tr", id: "role_#{role.id}")

        expect(role_html).to have_no_link(title: "Beenden")
      end
    end
  end
end
