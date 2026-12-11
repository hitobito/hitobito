# frozen_string_literal: true

#  Copyright (c) 2026, Hitobito AG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class CspReportsController < ActionController::Base
  skip_forgery_protection

  MAX_BODY_BYTES = 16.kilobytes

  def create
    report = parse_report
    capture(report) if report.is_a?(Hash)
    head :no_content
  end

  private

  def parse_report
    payload = JSON.parse(request.body.read(MAX_BODY_BYTES).to_s)
    payload["csp-report"] if payload.is_a?(Hash)
  rescue JSON::ParserError
    nil
  end

  def capture(report)
    directive = (report["effective-directive"] || report["violated-directive"]).to_s
    blocked_uri = strip_query(report["blocked-uri"])
    document_uri = strip_query(report["document-uri"])

    Sentry.capture_message("CSP violation: #{directive}", level: :warning) do |scope|
      scope.set_fingerprint(["csp-violation", directive, blocked_uri])
      scope.set_tags(csp_directive: directive, csp_disposition: report["disposition"].to_s)
      scope.set_extras(
        blocked_uri: blocked_uri,
        document_uri: document_uri,
        source_file: strip_query(report["source-file"]),
        line_number: report["line-number"],
        column_number: report["column-number"]
      )
    end
  end

  def strip_query(url)
    url.to_s.split(/[?#]/, 2).first
  end
end
