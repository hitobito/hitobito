# frozen_string_literal: true

#  Copyright (c) 2024-2026, Schweizer Alpen-Club. This file is part of hitobito and licensed under the
#  Affero General Public License version 3 or later. See the COPYING file at the top-level directory
#  or at https://github.com/hitobito/hitobito.

require "spec_helper"

describe OidcClaimSetup do
  let(:owner) { people(:top_leader) }
  let(:response) { :user_info }
  let(:token) { Doorkeeper::AccessToken.new(resource_owner_id: owner.id, scopes: scope.to_s) }
  let(:claim_keys) { claims.stringify_keys.keys }

  subject(:claims) { Doorkeeper::OpenidConnect::ClaimsBuilder.generate(token, response) }

  describe "email" do
    let(:scope) { :email }

    it "includes only person email" do
      expect(claim_keys).to eq %w[email]
      expect(claims[:email]).to eq "top_leader@example.com"
    end
  end

  describe "name" do
    let(:scope) { :name }

    it "includes person name attributes" do
      expect(claim_keys).to match_array %w[first_name last_name nickname address address_care_of
        address_addition street housenumber postbox zip_code town country given_name family_name]
    end
  end

  describe "with_roles" do
    let(:scope) { :with_roles }
    let(:role_claim) { JSON.parse(claims[:roles].first.to_json).symbolize_keys }

    it "includes more attributes and roles" do
      expect(claim_keys).to match_array %w[
        roles
        first_name
        last_name
        given_name
        family_name
        nickname
        address
        company_name
        company
        email
        address_care_of
        address_addition
        street
        housenumber
        postbox
        zip_code
        town
        country
        canton
        gender
        birthday
        primary_group_id
        language
        locale
      ]
    end

    it "roles include json structured role information" do
      expect(claims[:roles]).to have(1).item
      expect(role_claim).to eq({
        group_id: 954199476,
        group_name: "TopGroup",
        role: "Group::TopGroup::Leader",
        role_class: "Group::TopGroup::Leader",
        role_name: "Leader",
        permissions: %w[admin finance layer_and_below_full contact_data impersonation]
      })
    end
  end

  describe "name and with_roles combined" do
    let(:scope) { "name with_roles" }

    it "serves claims registered under both scopes once, with the owner's values" do
      expect(claims[:given_name]).to eq owner.first_name
      expect(claim_keys.count("given_name")).to eq 1
      expect(claim_keys).not_to include "with_roles_given_name"
    end

    it "uses the given resource owner instead of looking it up again" do
      expected = claims
      expect(Doorkeeper::OpenidConnect.configuration).not_to receive(:resource_owner_from_access_token)

      expect(Doorkeeper::OpenidConnect::ClaimsBuilder.generate(token, response, owner)).to eq expected
    end
  end

  describe "nextcloud" do
    let(:scope) { :nextcloud }

    context "when configured" do
      before { allow(Group::TopGroup::Leader).to receive(:nextcloud_group).and_return("test") }

      it "contains name and groups key" do
        expect(claim_keys).to eq %w[name groups]
      end

      it "name contain name of role" do
        expect(claims[:name]).to eq "Top Leader"
      end

      it "groups contain nextcloud group representation" do
        expect(claims[:groups]).to eq [
          {"gid" => "hitobito-test", "displayName" => "test"}
        ]
      end
    end
  end

  describe "managed_people" do
    let(:scope) { :managed_people }
    let(:managed) { people(:bottom_member) }

    around do |example|
      original = Settings.people.people_managers.api.enabled
      Settings.people.people_managers.api.enabled = true
      OidcClaimSetup.new.run
      example.run
      Settings.people.people_managers.api.enabled = original
    end

    before { PeopleManager.create!(manager: owner, managed: managed) }

    it "contains only the managed_people key" do
      expect(claim_keys).to eq %w[managed_people]
    end

    it "contains id and display name of the people the owner manages" do
      expect(claims[:managed_people]).to eq [{id: managed.id, name: managed.to_s}]
    end

    it "does not contain the owner's own managers" do
      PeopleManager.create!(manager: Fabricate(:person), managed: owner)

      expect(claims[:managed_people]).to eq [{id: managed.id, name: managed.to_s}]
    end
  end
end
