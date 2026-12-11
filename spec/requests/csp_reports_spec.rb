# frozen_string_literal: true

#  Copyright (c) 2026, Hitobito AG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

RSpec.describe "POST /csp-violation-reports", type: :request do
  let(:csp_report) do
    {
      "document-uri" => "https://example.com/healthz/mail?token=secret-doc",
      "blocked-uri" => "https://cdn.example.org/lib.js?key=secret-blocked",
      "effective-directive" => "script-src-elem",
      "violated-directive" => "script-src",
      "disposition" => "report",
      "source-file" => "https://example.com/app.js?v=1",
      "line-number" => 12,
      "column-number" => 3
    }
  end

  def post_report(body, content_type: "application/csp-report")
    post "/csp-violation-reports", params: body, headers: {"Content-Type" => content_type}
  end

  it "answers with no content" do
    allow(Sentry).to receive(:capture_message)

    post_report({"csp-report" => csp_report}.to_json)

    expect(response).to have_http_status(:no_content)
  end

  it "forwards the violation to Sentry without query strings" do
    scope = Sentry::Scope.new
    expect(Sentry).to receive(:capture_message)
      .with("CSP violation: script-src-elem", level: :warning) { |&block| block.call(scope) }

    post_report({"csp-report" => csp_report}.to_json)

    expect(scope.extra).to include(
      blocked_uri: "https://cdn.example.org/lib.js",
      document_uri: "https://example.com/healthz/mail",
      source_file: "https://example.com/app.js",
      line_number: 12
    )
    expect(scope.tags).to include(csp_directive: "script-src-elem", csp_disposition: "report")
    expect(scope.fingerprint).to eq(
      ["csp-violation", "script-src-elem", "https://cdn.example.org/lib.js"]
    )
  end

  it "ignores bodies that are not a CSP report" do
    expect(Sentry).not_to receive(:capture_message)

    post_report("not json")
    expect(response).to have_http_status(:no_content)

    post_report([1, 2].to_json)
    expect(response).to have_http_status(:no_content)
  end
end
