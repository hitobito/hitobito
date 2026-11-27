# frozen_string_literal: true

#  Copyright (c) 2024-2026, Schweizer Alpen-Club. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito

require "spec_helper"

describe EventResource, type: :resource do
  include Rails.application.routes.url_helpers
  let(:event) { events(:top_event) }
  let(:course) { events(:top_course) }

  describe "serialization" do
    before do
      params[:filter] = {id: {eq: event.id}}
    end

    let(:serialized_attrs) do
      [
        :application_closing_at,
        :application_contact_id,
        :application_opening_at,
        :application_conditions,
        :description,
        :description_html,
        :name,
        :cost,
        :created_at,
        :group_ids,
        :kind_id,
        :location,
        :maximum_participants,
        :contact_attrs,
        :required_contact_attrs,
        :places_available,
        :waiting_list_available,
        :external_application_possible,
        :motto,
        :external_applications,
        :external_application_link,
        :participations_visible,
        :type,
        :updated_at
      ]
    end

    it "works" do
      render
      data = jsonapi_data[0]

      expect(data.attributes.symbolize_keys.keys).to match_array [:id,
        :jsonapi_type] + serialized_attrs

      expect(data.id).to eq(event.id)
      expect(data.jsonapi_type).to eq("events")
      expect(data.attributes["type"]).to be_blank
    end

    describe "description" do
      it "is returned as plain text and as html" do
        event.update!(description: "<div>Erste Zeile<br><strong>fett</strong></div>")
        render
        attributes = jsonapi_data[0].attributes
        expect(attributes["description"]).to eq("Erste Zeile\nfett")
        expect(attributes["description_html"]).to include("<div>Erste Zeile<br><strong>fett</strong></div>")
      end

      it "is nil without description" do
        render
        attributes = jsonapi_data[0].attributes
        expect(attributes["description"]).to be_nil
        expect(attributes["description_html"]).to be_nil
      end
    end

    describe "privacy_policies" do
      let(:bottom_event) { Fabricate(:event, groups: [groups(:bottom_group_one_one)]) }

      def attach_policy(group, title)
        file = Rails.root.join("spec", "fixtures", "files", "images", "logo.png")
        policy = ActiveStorage::Blob.create_and_upload!(io: File.open(file, "rb"),
          filename: "#{title}.png", content_type: "image/png").signed_id
        group.update!(privacy_policy: policy, privacy_policy_title: title)
      end

      before do
        attach_policy(groups(:top_layer), "Datenschutz")
        allow(context).to receive(:rails_storage_proxy_url) { |blob| "/active_storage/#{blob.filename}" }
      end

      it "are only rendered on request" do
        render
        expect(jsonapi_data[0].attributes).not_to have_key("privacy_policies")
      end

      it "lists the policies of the event's layer hierarchy" do
        attach_policy(groups(:bottom_layer_one), "Ebene")
        params[:filter] = {id: {eq: bottom_event.id}}
        params[:extra_fields] = {events: "privacy_policies"}
        render

        policies = jsonapi_data[0].attributes["privacy_policies"]
        expect(policies).to match [
          include("group_id" => groups(:top_layer).id, "title" => "Datenschutz",
            "url" => "/active_storage/Datenschutz.png"),
          include("group_id" => groups(:bottom_layer_one).id, "title" => "Ebene",
            "url" => "/active_storage/Ebene.png")
        ]
      end

      it "looks up the policies once per layer" do
        other_event = Fabricate(:event, groups: [groups(:bottom_group_one_two)])
        params[:filter] = {id: {eq: [bottom_event.id, other_event.id].join(",")}}
        params[:extra_fields] = {events: "privacy_policies"}

        expect(Group::PrivacyPolicyFinder).to receive(:for).once.and_call_original
        render
        expect(jsonapi_data.map { |e| e.attributes["privacy_policies"].size }).to eq [1, 1]
      end
    end

    describe "contact attributes" do
      it "lists the attributes the event asks for and the required ones among them" do
        event.update!(required_contact_attrs: %w[street town], hidden_contact_attrs: %w[nickname])
        render

        attributes = jsonapi_data[0].attributes
        expect(attributes["contact_attrs"]).to include("first_name", "street", "phone_numbers")
        expect(attributes["contact_attrs"]).not_to include("nickname")
        expect(attributes["required_contact_attrs"]).to eq %w[email first_name last_name street town]
      end
    end

    describe "external_application_link" do
      it "is nil if not available" do
        render
        expect(jsonapi_data[0].attributes["external_application_link"]).to be_nil
      end

      it "is returned using first group" do
        event.update!(external_applications: true)
        render
        expect(jsonapi_data[0].attributes["external_application_link"]).to eq(
          "http://example.com/groups/834963567/public_events/783393749"
        )
      end
    end
  end

  describe "including" do
    it "may include event dates" do
      params[:include] = "dates"
      render
      date = d[0].sideload(:dates)[0]
      expect(date.label).to eq "Kurs"
      expect(date.location).to be_blank
      expect(date.start_at).to eq "2012-03-01T00:00:00+01:00"
      expect(date.finish_at).to be_blank
    end

    it "may include kind" do
      params[:include] = "kind"
      render
      expect(d[0].sideload(:kind)).to be_present
    end

    it "may include participations" do
      params[:include] = "participations"
      render
      expect(d[0].sideload(:participations)).to be_present
    end

    describe "questions" do
      let(:questions) { d[0].sideload(:questions) }

      before do
        params[:filter] = {id: {eq: event.id}}
        params[:include] = "questions"
      end

      it "includes application questions with their choices" do
        question = Fabricate(:event_question, event:, question: "Essen?", choices: "Vegi,Fleisch",
          multiple_choices: true, required: true)
        render

        expect(questions.map(&:id)).to eq [question.id]
        expect(questions[0].jsonapi_type).to eq "event_questions"
        expect(questions[0].attributes.except("id", "jsonapi_type")).to eq(
          "event_id" => event.id,
          "question" => "Essen?",
          "choices" => %w[Vegi Fleisch],
          "multiple_choices" => true,
          "required" => true,
          "position" => 1
        )
      end

      it "numbers questions in list order per event" do
        zebra, affe = %w[Zebra? Affe?].map { |q| Fabricate(:event_question, event:, question: q) }
        Fabricate(:event_question, event:, question: "Intern?", admin: true)
        Fabricate(:event_question, event: events(:top_course), question: "Andere?")
        render

        expect(questions.to_h { |q| [q.id, q.position] }).to eq(zebra.id => 1, affe.id => 2)
      end

      it "numbers questions alphabetically if they are listed so" do
        allow(Event::Question).to receive(:list_alphabetically).and_return(true)
        zebra, affe = %w[Zebra? Affe?].map { |q| Fabricate(:event_question, event:, question: q) }
        render

        expect(questions.to_h { |q| [q.id, q.position] }).to eq(affe.id => 1, zebra.id => 2)
      end

      it "returns no choices for free text questions" do
        Fabricate(:event_question, event:, question: "Allergien?")
        render

        expect(questions[0].choices).to eq []
      end

      it "excludes admin questions" do
        Fabricate(:event_question, event:, question: "Intern?", admin: true)
        render

        expect(questions).to be_empty
      end

      it "returns question and choices in the current locale" do
        Fabricate(:event_question, event:, question: "Essen?", choices: "Ja,Nein",
          question_fr: "Repas?", choices_fr: "Oui,Non")
        I18n.with_locale(:fr) { render }

        expect(questions[0].question).to eq "Repas?"
        expect(questions[0].choices).to eq %w[Oui Non]
      end
    end

    describe "contact_details" do
      let(:contact) do
        Fabricate(:person, first_name: "Kurt", last_name: "Kontakt", email: "kurt@example.com",
          street: "Kontaktweg", housenumber: "3", zip_code: "3000", town: "Bern")
      end
      let(:contact_details) { d[0].sideload(:contact_details) }

      before do
        event.update!(contact: contact)
        params[:filter] = {id: {eq: event.id}}
        params[:include] = "contact_details"
      end

      it "is identified by the event" do
        render

        expect(contact_details.jsonapi_type).to eq "event-contact-details"
        expect(contact_details.id).to eq event.id
      end

      it "includes all contact attributes by default" do
        render

        expect(contact_details.attributes).to include(
          "first_name" => "Kurt", "email" => "kurt@example.com", "street" => "Kontaktweg"
        )
      end

      it "excludes contact attributes that are not visible" do
        event.update!(visible_contact_attributes: %w[name])
        render

        expect(contact_details.attributes).to include("first_name" => "Kurt", "last_name" => "Kontakt")
        expect(contact_details.attributes.keys).not_to include(
          "email", "additional_emails", "street", "zip_code", "town", "additional_addresses",
          "phone_numbers", "social_accounts", "picture"
        )
      end

      it "includes only public contact accounts" do
        Fabricate(:phone_number, contactable: contact, number: "+41 79 111 11 11", public: true)
        Fabricate(:phone_number, contactable: contact, number: "+41 79 222 22 22", public: false)
        Fabricate(:social_account, contactable: contact, name: "kurt", public: true)
        render

        expect(contact_details.attributes["phone_numbers"].pluck("number"))
          .to eq ["+41 79 111 11 11"]
        expect(contact_details.attributes["social_accounts"].pluck("name")).to eq ["kurt"]
      end

      it "applies the visibility of each event to a shared contact" do
        course.update!(contact: contact, visible_contact_attributes: %w[name email])
        event.update!(visible_contact_attributes: %w[name address])
        params[:filter] = {id: {eq: [event.id, course.id]}}
        render

        details = d.to_h { |e| [e.id, e.sideload(:contact_details).attributes] }
        expect(details[event.id]).to include("street" => "Kontaktweg")
        expect(details[event.id].keys).not_to include("email")
        expect(details[course.id]).to include("email" => "kurt@example.com")
        expect(details[course.id].keys).not_to include("street")
      end

      it "is empty for events without contact" do
        event.update!(contact: nil)
        render

        expect(contact_details).to be_nil
      end

      it "loads contact accounts without N+1 queries" do
        course.update!(contact: Fabricate(:person))
        [contact, course.contact].each do |person|
          Fabricate(:phone_number, contactable: person, public: true)
          Fabricate(:social_account, contactable: person, public: true)
        end
        params[:filter] = {id: {eq: [event.id, course.id]}}

        expect { render }.to make.db_queries.with("PhoneNumber Load" => 1, "SocialAccount Load" => 1)
      end
    end
  end

  describe "filtering" do
    let(:group) { groups(:top_group) }

    describe "by kind_id" do
      it "returns only event matching kind id" do
        params[:filter] = {kind_id: event_kinds(:slk).id}
        render
        expect(jsonapi_data).to have(1).items
      end
    end

    describe "by updated_at" do
      it "returns only event matching kind id" do
        course.update_columns(updated_at: 1.week.ago)
        event.update_columns(updated_at: 1.day.ago)
        params[:filter] = {updated_at: {gte: 2.days.ago.to_date.to_s}}
        render
        expect(jsonapi_data).to have(1).items
        expect(jsonapi_data[0].id).to eq event.id
      end
    end

    describe "by type" do
      it "includes exact type" do
        params[:filter] = {type: "Event::Course"}
        render
        expect(jsonapi_data).to have(1).item
        expect(jsonapi_data[0].id).to eq course.id
      end

      it "treats 'null' vale as nil type" do
        params[:filter] = {type: "null"}
        render
        expect(jsonapi_data).to have(1).item
        expect(jsonapi_data[0].id).to eq event.id
      end

      it "can combine filters" do
        params[:filter] = {type: "null,Event::Course"}
        render
        expect(jsonapi_data).to have(2).items
      end
    end

    describe "by group_id" do
      let(:top_layer) { groups(:top_layer) }
      let(:top_group) { groups(:top_group) }
      let!(:other) { Fabricate(:event, groups: [groups(:top_group)]) }

      it "returns only events matching group_ids" do
        params[:filter] = {group_id: top_group.id}
        render
        expect(jsonapi_data).to have(1).items
      end

      it "returns all if multiple matches" do
        params[:filter] = {group_id: [top_group.id, top_layer.id]}
        render
        expect(jsonapi_data).to have(3).items
      end

      it "excludes events of given group_ids" do
        params[:filter] = {group_id: {not_eq: top_group.id}}
        render
        expect(jsonapi_data.map(&:id)).to match_array [event.id, course.id]
      end
    end

    describe "by before_or_on" do
      it "filters using Event::before_or_on" do
        event.dates.first.update(start_at: "2012-02-28")
        params[:filter] = {before_or_on: "2012-02-28"}
        expect(Event).to receive(:before_or_on).with(Date.new(2012, 2, 28)).and_call_original
        render
        expect(jsonapi_data).to have(1).item
        expect(jsonapi_data[0].id).to eq event.id
      end
    end

    describe "by after_or_on" do
      it "filters using Event::after_or_on" do
        event.dates.first.update(start_at: "2012-03-5")
        params[:filter] = {after_or_on: "2012-03-02"}
        expect(Event).to receive(:after_or_on).with(Date.new(2012, 3, 2)).and_call_original
        render
        expect(jsonapi_data).to have(1).item
        expect(jsonapi_data[0].id).to eq event.id
      end
    end

    describe "by application_open" do
      before do
        Event.update_all(external_applications: false)
        event.update_columns(external_applications: true, application_opening_at: Date.yesterday,
          application_closing_at: Date.tomorrow)
        course.update_columns(external_applications: true, application_opening_at: nil,
          application_closing_at: Date.yesterday)
      end

      it "returns events with external applications in their application period" do
        params[:filter] = {application_open: true}
        render
        expect(jsonapi_data.map(&:id)).to eq [event.id]
      end

      it "returns all other events if false" do
        params[:filter] = {application_open: false}
        render
        expect(jsonapi_data.map(&:id)).to include(course.id)
        expect(jsonapi_data.map(&:id)).not_to include(event.id)
      end

      it "excludes events without external applications" do
        event.update_columns(external_applications: false)
        params[:filter] = {application_open: true}
        render
        expect(jsonapi_data).to be_empty
      end

      it "excludes events whose application period starts later" do
        event.update_columns(application_opening_at: Date.tomorrow)
        params[:filter] = {application_open: true}
        render
        expect(jsonapi_data).to be_empty
      end
    end
  end
end
