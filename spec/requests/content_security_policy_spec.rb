# frozen_string_literal: true

#  Copyright (c) 2026, Hitobito AG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

RSpec.describe "Content-Security-Policy", type: :request do
  let(:report_only_header) { response.headers["Content-Security-Policy-Report-Only"] }

  before { get "/users/sign_in" }

  it "reports violations without blocking them by default" do
    expect(report_only_header).to be_present
    expect(response.headers["Content-Security-Policy"]).to be_nil
  end

  it "keeps the nonce for later requests of the same session" do
    nonce = response.body[/<meta name="csp-nonce" content="([^"]+)"/, 1]

    get "/users/sign_in"

    expect(response.body[/<meta name="csp-nonce" content="([^"]+)"/, 1]).to eq(nonce)
  end

  it "disables browser features the application does not use" do
    expect(response.headers["Permissions-Policy"]).to include("camera=()", "microphone=()", "geolocation=()")
  end

  it "only allows scripts carrying the nonce of this response" do
    nonce = response.body[/<meta name="csp-nonce" content="([^"]+)"/, 1]

    expect(nonce).to be_present
    expect(report_only_header).to include("script-src 'self' 'nonce-#{nonce}'")
    script_src = report_only_header[/script-src[^;]*/]
    expect(script_src).not_to include("unsafe-inline")
  end
end
