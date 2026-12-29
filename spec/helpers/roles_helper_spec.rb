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

  describe "#link_action_role_end_or_destroy" do
    let(:group) { groups(:bottom_layer_one) }
    let(:return_url) { "/groups/1/people/2/history" }
    let(:link) { Capybara::Node::Simple.new(link_action_role_end_or_destroy(role, return_url:).to_s) }

    let(:destroy_path) { group_role_path(group, role, return_url:) }

    def build_role(**attrs)
      Fabricate(Group::BottomLayer::Member.sti_name, group: group, **attrs)
    end

    context "active role" do
      let(:role) { build_role(start_on: 1.year.ago) }

      it "links to ending the role" do
        expect(link).to have_css("a[href='#{destroy_path}'][title=Beenden] .fa-circle-stop")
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
  end

  describe "#role_destroy_column_title" do
    let(:ending) { Role.new(start_on: 1.year.ago) }
    let(:future) { Role.new(start_on: 1.month.from_now) }
    let(:ended) { Role.new(start_on: 3.years.ago, end_on: 2.years.ago) }

    it "is end if any role will be ended" do
      expect(role_destroy_column_title([ending, future])).to eq "Beenden"
    end

    it "is delete if all roles will be deleted" do
      expect(role_destroy_column_title([future, ended])).to eq "Löschen"
    end
  end
end
