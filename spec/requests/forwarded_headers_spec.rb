# frozen_string_literal: true

#  Copyright (c) 2026, Hitobito AG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

RSpec.describe "Forwarded headers", type: :request do
  let(:client_ip) { "2a02:168:a60d:10:a07b:b77d:e625:676" }

  # As sent by the OpenShift router: the IPv6 address in Forwarded lacks quotes and brackets.
  let(:headers) do
    {
      "X-Forwarded-For" => "#{client_ip}, 10.126.6.39",
      "Forwarded" => "for=#{client_ip};host=www.example.com;proto=http"
    }
  end

  it "takes the IPv6 client from X-Forwarded-For" do
    get "/users/sign_in", headers: headers

    expect(response).to have_http_status(:ok)
    expect(request.remote_ip).to eq(client_ip)
  end
end
