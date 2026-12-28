# frozen_string_literal: true

#  Copyright (c) 2026, Schweizer Wanderwege. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe JsonApi::OpenapiController, type: [:request] do
  describe "GET #show" do
    let(:json) { JSON.parse(response.body) }
    let(:where_exists) { {"$ref" => "#/components/parameters/people_where_exists"} }

    def parameters(path)
      json.dig("paths", path, "get", "parameters")
    end

    before { get "/api/openapi.json" }

    it "offers where_exists on index actions with the supported relationships" do
      expect(parameters("/api/people")).to include(where_exists)
      supported = json.dig("components", "parameters", "people_where_exists", "schema", "items", "enum")
      expect(supported).to include("roles", "phone_numbers")
      expect(supported).not_to include("layer_group")
    end

    it "does not offer where_exists on show actions" do
      expect(parameters("/api/people/{id}")).not_to include(where_exists)
    end

    it "does not offer where_exists on resources without supported relationships" do
      expect(json.dig("components", "parameters")).not_to have_key("group_types_where_exists")
    end
  end
end
