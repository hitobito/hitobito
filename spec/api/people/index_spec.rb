# frozen_string_literal: true

#  Copyright (c) 2023-2026, Schweizer Alpen-Club. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito

require "rails_helper"

RSpec.describe "people#index", type: :request do
  it_behaves_like "jsonapi authorized requests", required_scopes: [:people] do
    let(:params) { {} }

    subject(:make_request) do
      jsonapi_get "/api/people", params:
    end

    describe "basic fetch" do
      it "works" do
        expect(PersonResource).to receive(:all).and_call_original
        make_request
        expect(response.status).to eq(200), response.body
        expect(d.map(&:jsonapi_type).uniq).to match_array(["people"])
        expect(d.map(&:id)).to match_array(people(:top_leader, :bottom_member).pluck(:id))
      end
    end

    describe "unsupported param include" do
      let(:params) { {include: "foobar"} }

      it "reports 400 instead of server error" do
        make_request
        expect(response.status).to eq(400), response.body
        expect(response.body).to include("Unsupported include parameter")
      end
    end

    describe "malformed param include" do
      let(:params) { {include: "[layer_group]"} }

      it "reports 400 instead of server error" do
        make_request
        expect(response.status).to eq(400), response.body
        expect(response.body).to include("Unsupported include parameter")
      end
    end

    describe "unsupported param stats" do
      let(:params) { {stats: {total: "count,sum"}} }

      it "reports 400 instead of server error" do
        make_request
        expect(response.status).to eq(400), response.body
        expect(response.body).to include("Unsupported stat")
      end
    end

    describe "email matching" do
      let(:params) { {filter: {email: {match: people(:top_leader).email}}} }

      it "works" do
        expect(PersonResource).to receive(:all).and_call_original
        make_request
        expect(response.status).to eq(200), response.body
        expect(d.map(&:jsonapi_type).uniq).to match_array(["people"])
        expect(d.map(&:id)).to match_array([people(:top_leader).id])
      end
    end

    describe "where_exists" do
      let(:params) { {where_exists: "roles", filter: {roles: {type: "Group::BottomLayer::Member"}}} }

      it "returns only the people having a matching role" do
        make_request
        expect(response.status).to eq(200), response.body
        expect(d.map(&:id)).to eq([people(:bottom_member).id])
      end
    end

    describe "where_exists with a filter that widens the default scope" do
      let(:params) do
        {where_exists: "roles",
         filter: {roles: {active: 2.years.ago.to_date.to_s, type: "Group::BottomGroup::Member"}}}
      end

      it "matches roles that only that filter reaches" do
        Fabricate(Group::BottomGroup::Member.sti_name, person: people(:bottom_member),
          group: groups(:bottom_group_one_one), start_on: 3.years.ago, end_on: 1.year.ago)
        make_request
        expect(response.status).to eq(200), response.body
        expect(d.map(&:id)).to eq([people(:bottom_member).id])
      end
    end

    describe "where_exists with several relationships" do
      let(:params) { {where_exists: "roles,phone_numbers"} }

      it "returns only the people matching all of them" do
        Fabricate(:phone_number, contactable: people(:top_leader))
        make_request
        expect(response.status).to eq(200), response.body
        expect(d.map(&:id)).to eq([people(:top_leader).id])
      end
    end

    describe "where_exists reaching deeper than include" do
      let(:params) do
        {include: "roles",
         where_exists: "roles.group",
         filter: {"roles.group.id" => groups(:bottom_layer_one).id}}
      end

      it "restricts the people and still includes the roles" do
        make_request
        expect(response.status).to eq(200), response.body
        expect(d.map(&:id)).to eq([people(:bottom_member).id])
        expect(json["included"].pluck("type").uniq).to eq(["roles"])
      end
    end

    describe "include reaching deeper than where_exists" do
      let(:params) do
        {include: "roles.group",
         where_exists: "roles",
         filter: {roles: {type: "Group::BottomLayer::Member"}}}
      end

      it "restricts the people and includes both levels" do
        make_request
        expect(response.status).to eq(200), response.body
        expect(d.map(&:id)).to eq([people(:bottom_member).id])
        expect(json["included"].pluck("type").uniq).to match_array(%w[roles groups])
      end
    end

    describe "where_exists with the same resource via two paths" do
      let(:params) do
        {where_exists: "primary_group,roles.group",
         filter: {"primary_group.id" => groups(:top_group).id,
                  "roles.group.id" => groups(:bottom_layer_one).id}}
      end

      it "applies each filter only to its own path" do
        make_request
        expect(response.status).to eq(200), response.body
        expect(d).to be_empty
      end

      context "with a person matching both paths" do
        before do
          Fabricate(Group::BottomLayer::Member.sti_name, person: people(:top_leader),
            group: groups(:bottom_layer_one))
        end

        it "returns that person" do
          make_request
          expect(response.status).to eq(200), response.body
          expect(d.map(&:id)).to eq([people(:top_leader).id])
        end
      end
    end

    describe "where_exists with an unknown relationship" do
      let(:params) { {where_exists: "bogus"} }

      it "reports 400 instead of server error" do
        make_request
        expect(response.status).to eq(400), response.body
      end
    end

    describe "where_exists on a relationship without database association" do
      let(:params) { {where_exists: "layer_group"} }

      it "reports 400 instead of server error" do
        make_request
        expect(response.status).to eq(400), response.body
      end
    end

    describe "nil filtering" do
      before do
        people(:top_leader).update!(nickname: "Toppy")
        people(:bottom_member).update!(nickname: nil)
      end

      context "with an empty value" do
        let(:params) { {filter: {nickname: ""}} }

        it "returns the people without a value" do
          make_request
          expect(response.status).to eq(200), response.body
          expect(d.map(&:id)).to match_array([people(:bottom_member).id])
        end
      end
    end

    describe "unsupported filter operator" do
      let(:params) { {filter: {nickname: {ne: ""}}} }

      it "reports 400 instead of server error" do
        make_request
        expect(response.status).to eq(400), response.body
        expect(errors[0].title).to eq "Unsupported operator"
        expect(errors[0].detail).to start_with "The operator is not supported: " \
          "Message: PersonResource: Tried to filter :nickname on operator :ne"
      end
    end

    describe "layer_group" do
      let(:params) { {include: "layer_group"} }

      it "does return empty list when person does not have primary group" do
        people(:top_leader).update!(primary_group_id: nil)
        make_request
        expect(response.status).to eq(200), response.body
        expect(d.find { |person| person.id == people(:top_leader).id }.relationships[:layer_group][:data]).to be_nil
      end
    end

    it "returns people with event_participations" do
      jsonapi_get "/api/people", params: {include: "event_participations"}
      expect(response.status).to eq(200), response.body
      expect(response_body.dig(:included, 0, :type)).to eq "event_participations"
    end

    it "does not return the public contacts of people which are not readable" do
      other = Fabricate(:person)
      phone_number = Fabricate(:phone_number, contactable: other, public: true)

      jsonapi_get "/api/people", params: {include: "phone_numbers"}
      expect(response.status).to eq(200), response.body
      expect(d.map(&:id)).not_to include(other.id)
      expect(json["included"].to_a.pluck("id")).not_to include(phone_number.id.to_s)
    end

    describe "contact account category_name" do
      let(:params) do
        {include: "phone_numbers", extra_fields: {phone_numbers: "category_name"}}
      end
      let!(:phone_number) do
        Fabricate(:phone_number, contactable: people(:top_leader),
          category: contact_account_categories(:phone_number_person_mobile))
      end

      it "returns the translated category name" do
        make_request
        expect(response.status).to eq(200), response.body
        node = included("phone_numbers").find { |n| n.id == phone_number.id }
        expect(node[:category_name]).to eq(phone_number.category.name)
      end
    end
  end
end
