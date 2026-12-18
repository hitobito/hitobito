# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "json"
require "net/http"

module Transifex
  # Minimal client of the Transifex API v3, used by Transifex::TranslationPush
  class Api
    URL = "https://rest.api.transifex.com"
    BULK_SIZE = 150

    def initialize(token)
      @token = token
    end

    # key => id of the resource string. Keys are stored with or without the locale prefix.
    def string_ids(resource_id)
      get_all("/resource_strings", "filter[resource]" => resource_id).to_h do |string|
        [string.dig("attributes", "key").sub(/\Ade\./, ""), string["id"]]
      end
    end

    # id of the resource string => [id of the translation, strings]
    def translations(resource_id, language)
      params = {"filter[resource]" => resource_id, "filter[language]" => "l:#{language}"}
      get_all("/resource_translations", params).to_h do |translation|
        [translation.dig("relationships", "resource_string", "data", "id"),
          [translation["id"], translation.dig("attributes", "strings")]]
      end
    end

    def update(changes)
      changes.each_slice(BULK_SIZE) do |slice|
        data = slice.map do |change|
          {id: change.translation_id, type: "resource_translations",
           attributes: {strings: change.strings}}
        end
        request(Net::HTTP::Patch, URI("#{URL}/resource_translations"), {data:},
          "application/vnd.api+json;profile=\"bulk\"")
      end
    end

    private

    def get_all(path, params)
      uri = URI("#{URL}#{path}?#{URI.encode_www_form(params)}")
      data = []
      while uri
        body = request(Net::HTTP::Get, uri)
        data.concat(body["data"])
        uri = body.dig("links", "next") && URI(body.dig("links", "next"))
      end
      data
    end

    def request(klass, uri, body = nil, content_type = "application/vnd.api+json")
      request = klass.new(uri, "Authorization" => "Bearer #{@token}",
        "Content-Type" => content_type)
      request.body = body.to_json if body
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(request) }
      unless response.is_a?(Net::HTTPSuccess)
        raise "Transifex API #{response.code}: #{response.body}"
      end

      JSON.parse(response.body)
    end
  end
end
