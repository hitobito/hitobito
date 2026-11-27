# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "rails_helper"

describe "event_registrations#create", type: :request do
  let(:event) { events(:top_event) }

  before do
    allow(FeatureGate).to receive(:enabled?).and_call_original
    allow(FeatureGate).to receive(:enabled?).with("event.api_registrations").and_return(true)
    event.update_columns(external_applications: true, application_opening_at: nil,
      application_closing_at: nil)
    service_tokens(:permitted_top_layer_token)
      .update!(register_event_participations: true, permission: :layer_and_below_full)
  end

  it_behaves_like "jsonapi authorized requests", person: nil,
    required_scopes: [:register_event_participations] do
    let(:attributes) { {first_name: "Anna", last_name: "Muster", email: "anna@example.com"} }
    let(:payload) { {data: {type: "event_registrations", attributes:}} }

    subject(:make_request) do
      jsonapi_post "/api/events/#{event.id}/registrations", payload
    end

    it "registers a new person and answers only with the registration status" do
      question = Fabricate(:event_question, event:, choices: "Ja,Nein")
      attributes[:answers] = [{question_id: question.id, answer: "Nein"}]

      expect { make_request }.to change { Person.count }.by(1)
        .and change { event.participations.count }.by(1)

      expect(response.status).to eq(201), response.body
      expect(json["data"]["type"]).to eq "event_registrations"
      expect(json["data"]["attributes"]).to eq("registration_status" => "participant")
      expect(json["data"]["id"]).to match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)
      expect(response.body).not_to include("anna")
      expect(response.media_type).to eq "application/vnd.api+json"
      person = Person.find_by(email: "anna@example.com")
      participation = event.participations.find_by(participant: person)
      expect(participation.answers.find_by(question:).answer).to eq "Nein"
    end

    it "answers with the status of an existing registration" do
      person = Fabricate(:person)
      Fabricate(:event_participation, event:, participant: person, active: true)
      attributes.merge!(email: person.email, first_name: person.first_name,
        last_name: person.last_name)

      expect { make_request }.not_to change { Event::Participation.count }
      expect(response.status).to eq(201), response.body
      expect(json["data"]["attributes"]).to eq("registration_status" => "participant")
    end

    it "registers the phone numbers in their categories" do
      attributes[:phone_numbers] = [{number: "079 123 45 67"},
        {number: "031 123 45 67", category_key: "landline"}]
      make_request

      expect(response.status).to eq(201), response.body
      person = Person.find_by(email: "anna@example.com")
      expect(person.phone_numbers.map { |phone| [phone.number, phone.category.key] })
        .to match_array [["+41 79 123 45 67", "mobile"], ["+41 31 123 45 67", "landline"]]
    end

    it "points to unknown phone number categories" do
      attributes[:phone_numbers] = [{number: "079 123 45 67", category_key: "pager"}]
      make_request

      expect(response.status).to eq(422), response.body
      expect(json["errors"]).to include(include(
        "source" => {"pointer" => "/data/attributes/phone_numbers"},
        "detail" => "Telefonnummern enthalten die unbekannte Kategorie pager",
        "meta" => include("code" => "unknown_category")
      ))
    end

    it "points to invalid attributes" do
      attributes.delete(:last_name)
      make_request

      expect(response.status).to eq(422), response.body
      expect(json["errors"]).to include(include(
        "source" => {"pointer" => "/data/attributes/last_name"},
        "detail" => "Nachname muss ausgefüllt werden",
        "meta" => include("code" => "blank")
      ))
    end

    it "points to invalid answers" do
      question = Fabricate(:event_question, event:, question: "Essen?", choices: "Ja,Nein")
      attributes[:answers] = [{question_id: question.id, answer: "Vielleicht"}]
      make_request

      expect(response.status).to eq(422), response.body
      expect(json["errors"]).to include(include(
        "source" => {"pointer" => "/data/attributes/answers"},
        "detail" => "Antworten zur Frage «Essen?» sind ungültig",
        "meta" => include("code" => "invalid_answer")
      ))
    end

    it "rejects invalid dates like the other person endpoints" do
      attributes[:birthday] = "2000-02-30"
      make_request

      expect(response.status).to eq(400), response.body
      expect(json["errors"]).to include(include(
        "source" => {"pointer" => "data/attributes/birthday"}
      ))
    end

    it "rejects registrations for closed events" do
      event.update_columns(external_applications: false)
      make_request

      expect(response.status).to eq(422), response.body
      expect(json["errors"]).to include(include("meta" => include("code" => "event_not_open")))
    end

    it "rejects existing people with roles outside of the token's layers only" do
      service_token.update!(permission: :layer_full)
      attributes.merge!(email: people(:bottom_member).email, first_name: "Bottom",
        last_name: "Member")
      make_request

      expect(response.status).to eq(422), response.body
      expect(json["errors"]).to include(include(
        "source" => {"pointer" => "/data/attributes/email"},
        "detail" => "Haupt-E-Mail gehört zu einer Person, die über diesen Zugang nicht " \
          "angemeldet werden kann",
        "meta" => include("code" => "not_registrable")
      ))
    end

    it "forbids registrations for events outside of the token's layers" do
      service_token.update!(layer_group_id: groups(:bottom_layer_one).id)
      make_request

      expect(response.status).to eq(403), response.body
    end

    it "forbids registrations if the feature is disabled" do
      allow(FeatureGate).to receive(:enabled?).with("event.api_registrations").and_return(false)
      make_request

      expect(response.status).to eq(403), response.body
    end

    it "returns not found for unknown events" do
      jsonapi_post "/api/events/0/registrations", payload

      expect(response.status).to eq(404), response.body
    end
  end
end
