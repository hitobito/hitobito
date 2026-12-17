# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito

require "spec_helper"

describe RolesHelper do
  include ActionHelper
  include FormatHelper
  include I18nHelper
  include LayoutHelper
  include UtilityHelper

  describe "#link_action_role_destroy" do
    let(:group) { groups(:bottom_layer_one) }
    let(:permitted_actions) { [:destroy, :hard_destroy] }
    let(:return_url) { "/groups/1/people/2/history" }
    let(:link) { Capybara::Node::Simple.new(link_action_role_destroy(role, return_url:).to_s) }

    let(:destroy_path) { group_role_path(group, role, return_url:) }
    let(:hard_destroy_path) { hard_destroy_group_role_path(group, role, return_url:) }

    before { allow(self).to receive(:can?) { |action, _| permitted_actions.include?(action) } }

    def build_role(**attrs)
      Fabricate(Group::BottomLayer::Member.sti_name, group: group, **attrs)
    end

    shared_examples "hard destroy link" do
      it "links to hard destroy with confirmation" do
        expect(link).to have_css("a[href='#{hard_destroy_path}'][data-method=delete]" \
          "[data-confirm*='endgültig'] .fa-trash-alt")
      end

      it "is blank without hard_destroy permission" do
        permitted_actions.delete(:hard_destroy)
        expect(link).to have_no_css("a")
      end
    end

    context "active role" do
      let(:role) { build_role(start_on: 1.year.ago) }

      it "links to ending the role" do
        expect(link).to have_css("a[href='#{destroy_path}'][title=Beenden] .fa-circle-stop")
      end

      it "is blank without destroy permission" do
        permitted_actions.delete(:destroy)
        expect(link).to have_no_css("a")
      end
    end

    context "role starting today" do
      let(:role) { build_role(start_on: Date.current) }

      it "links to deleting the role" do
        expect(link).to have_css("a[href='#{destroy_path}'][title=Löschen] .fa-trash-alt")
      end
    end

    context "future role" do
      let(:role) { build_role(start_on: 1.month.from_now) }

      it "links to deleting the role" do
        expect(link).to have_css("a[href='#{destroy_path}'][title=Löschen] .fa-trash-alt")
      end
    end

    context "ended role" do
      let(:role) { build_role(start_on: 3.years.ago, end_on: 2.years.ago) }

      it_behaves_like "hard destroy link"
    end

    context "archived role without end date" do
      let(:role) { build_role(start_on: 3.years.ago, archived_at: 1.day.ago) }

      it_behaves_like "hard destroy link"
    end
  end

  describe "#role_destroy_column_title" do
    let(:ending) { Role.new(start_on: 1.year.ago) }
    let(:future) { Role.new(start_on: 1.month.from_now) }
    let(:ended) { Role.new(start_on: 3.years.ago, end_on: 2.years.ago) }
    let(:archived) { Role.new(start_on: 3.years.ago, archived_at: 1.day.ago) }

    it "is end if any role will be ended" do
      expect(role_destroy_column_title([ending, future])).to eq "Beenden"
    end

    it "is delete if all roles will be deleted" do
      expect(role_destroy_column_title([future, ended, archived])).to eq "Löschen"
    end
  end
end
