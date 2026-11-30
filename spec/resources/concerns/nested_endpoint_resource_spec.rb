# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe NestedEndpointResource do
  let(:resource) { SelfRegistrationResource }

  it "registers the endpoint with a placeholder for the parent id" do
    expect(resource.endpoint[:full_path]).to eq(:"/api/groups/1/self_registrations")
  end

  it "allows the configured actions for any parent id" do
    expect(resource.allow_request?("/api/groups/42/self_registrations", {}, :create)).to eq(true)
    expect(resource.allow_request?("/api/groups/42/self_registrations.jsonapi", {}, :create))
      .to eq(true)
  end

  it "rejects other actions" do
    expect(resource.allow_request?("/api/groups/42/self_registrations", {}, :index)).to eq(false)
  end

  it "rejects other paths" do
    expect(resource.allow_request?("/api/groups/self_registrations", {}, :create)).to eq(false)
    expect(resource.allow_request?("/api/groups/42/people", {}, :create)).to eq(false)
    expect(resource.allow_request?("/api/events/42/self_registrations", {}, :create)).to eq(false)
    expect(resource.allow_request?("/api/groups/4/2/self_registrations", {}, :create)).to eq(false)
    expect(resource.allow_request?("/api/groups/42/self_registrations/1", {}, :create))
      .to eq(false)
  end
end
