# frozen_string_literal: true

#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Event::ParticipationsController do
  let(:group) { groups(:top_layer) }

  let!(:other_course) do
    other = Fabricate(:course, groups: [group], kind: course.kind)
    other.dates << Fabricate(:event_date, event: other, start_at: course.dates.first.start_at)
    other
  end

  let(:course) do
    course = Fabricate(:course, groups: [group], priorization: true)
    course.questions << Fabricate(:event_question, event: course)
    course.questions << Fabricate(:event_question, event: course)
    course.dates << Fabricate(:event_date, event: course)
    course
  end

  let(:participation) do
    p = Fabricate(:event_participation,
      event: course,
      application: Fabricate(:event_application,
        priority_1: course,
        priority_2: Fabricate(:course, kind: course.kind)))
    p.answers.detect { |a| a.question_id == course.questions[0].id }.update!(answer: "juhu")
    p.answers.detect { |a| a.question_id == course.questions[1].id }.update!(answer: "blabla")
    p
  end

  let(:user) { people(:top_leader) }

  before do
    user.qualifications << Fabricate(:qualification, qualification_kind: qualification_kinds(:gl),
      start_at: course.dates.first.start_at)
    sign_in(user)
  end

  context "GET index" do
    before do
      @leader, @participant = *create(Event::Role::Leader, course.participant_types.first)

      update_person(@participant, first_name: "Al", last_name: "Barns", nickname: "al",
        town: "Eye", street: "Spring Road", zip_code: "3000",
        birthday: "21.10.1978")
      update_person(@leader, first_name: "Joe", last_name: "Smith", nickname: "js",
        town: "Stoke", street: "Howard Street", zip_code: "8000",
        birthday: "1.3.1992")
    end

    it "lists participant and leader group by default" do
      get :index, params: {group_id: group.id, event_id: course.id}
      expect(assigns(:participations)).to eq [@participant, @leader]
      expect(assigns(:person_add_requests)).to eq([])
      expect(assigns(:pagination_options)).to eq(total_pages: 1, current_page: 1, per_page: 50)
    end

    it "pages correctly" do
      allow(Kaminari.config).to receive(:default_per_page).and_return(1)
      get :index, params: {group_id: group.id, event_id: course.id}
      expect(assigns(:participations)).to have(1).item
      expect(assigns(:pagination_options)).to eq(total_pages: 2, current_page: 1, per_page: 1)
    end

    it "lists particpant and leader group by default order by role if specific in settings" do
      allow(Settings.people).to receive_messages(default_sort: "role")
      get :index, params: {group_id: group.id, event_id: course.id}
      expect(assigns(:participations)).to eq [@leader, @participant]
    end

    it "does not return ambiguous records when ordering by role" do
      allow(Settings.people).to receive_messages(default_sort: "role")
      @leader.roles.create!(type: Event::Role::Participant)

      get :index, params: {group_id: group.id, event_id: course.id}
      expect(assigns(:participations).count).to eq 2
    end

    it "lists only leader_group" do
      get :index, params: {group_id: group.id, event_id: course.id, filters: {participant_type: :teamers}}
      expect(assigns(:participations)).to eq [@leader]
    end

    it "lists only participant_group" do
      get :index, params: {group_id: group.id, event_id: course.id, filters: {participant_type: :participants}}
      expect(assigns(:participations)).to eq [@participant]
    end

    it "generates pdf labels" do
      get :index, format: :pdf, params: {
        group_id: group, event_id: course.id, label_format_id: label_formats(:standard).id
      }

      expect(@response.media_type).to eq("application/pdf")
      expect(people(:top_leader).reload.last_label_format).to eq(label_formats(:standard))
    end

    it "exports csv files" do
      expect do
        get :index, params: {group_id: group, event_id: course.id}, format: :csv
        expect(flash[:notice]).to include(
          "Export wird im Hintergrund gestartet und kann nach Fertigstellung " \
          'auf der Übersicht "Exporte und Aufgaben"'
        )
      end.to change(Delayed::Job, :count).by(1)
    end

    it "exports xlsx files" do
      expect do
        get :index, params: {group_id: group, event_id: course.id}, format: :xlsx
        expect(flash[:notice]).to include(
          "Export wird im Hintergrund gestartet und kann nach Fertigstellung " \
          'auf der Übersicht "Exporte und Aufgaben"'
        )
      end.to change(Delayed::Job, :count).by(1)
    end

    it "renders email addresses with additional ones" do
      e1 = Fabricate(:additional_email, contactable: @participant.person, mailings: true)
      Fabricate(:additional_email, contactable: @leader.person, mailings: false)
      get :index, params: {group_id: group, event_id: course.id}, format: :email
      expect(@response.body.split(",")).to match_array([
        @participant.person.email,
        @leader.person.email,
        e1.email
      ])
    end

    it "loads pending person add requests" do
      r1 = Person::AddRequest::Event.create!(
        person: Fabricate(:person),
        requester: Fabricate(:person),
        body: course,
        role_type: course.class.role_types.first.sti_name
      )

      get :index, params: {group_id: group.id, event_id: course.id}
      expect(assigns(:participations)).to eq [@participant, @leader]
      expect(assigns(:person_add_requests)).to eq([r1])
    end

    it "renders json" do
      get :index, params: {group_id: group.id, event_id: course.id}, format: :json
      json = JSON.parse(response.body).deep_symbolize_keys
      expect(json[:current_page]).to eq 1
      expect(json[:total_pages]).to eq 1
      expect(json[:next_page_link]).to be_nil
      expect(json[:prev_page_link]).to be_nil
      expect(json[:event_participations]).to have(2).items
    end

    it "renders json for service token user" do
      allow(controller).to receive_messages(current_user: nil)

      get :index, params: {group_id: group.id, event_id: course.id, token: "PermittedToken"},
        format: :json
      json = JSON.parse(response.body).deep_symbolize_keys
      expect(json[:current_page]).to eq 1
    end

    it "redirects for service token csv request" do
      allow(controller).to receive_messages(current_user: nil)

      get :index, params: {group_id: group.id, event_id: course.id, token: "PermittedToken"},
        format: :csv
      expect(response).to redirect_to group_event_participations_path(group, course, returning: true)
    end

    it "shows the correct timestamps on the participation instances" do
      created_at = 2.days.ago.change(usec: 0)
      updated_at = 1.day.ago.change(usec: 0)
      Event::Participation.update_all(created_at:, updated_at:)

      get :index, params: {group_id: group.id, event_id: course.id}

      expect(assigns(:participations)).to eq [@participant, @leader]
      expect(assigns(:participations).map(&:created_at)).to eq [created_at, created_at]
      expect(assigns(:participations).map(&:updated_at)).to eq [updated_at, updated_at]
    end

    context "sorting" do
      %w[first_name last_name nickname zip_code town birthday].each do |attr|
        it "sorts based on #{attr}" do
          get :index, params: {group_id: group, event_id: course.id, sort: attr, sort_dir: :asc}
          expect(assigns(:participations)).to eq([@participant, @leader])
        end
      end

      it "sorts based on role" do
        get :index, params: {group_id: group, event_id: course.id, sort: :roles, sort_dir: :asc}
        expect(assigns(:participations)).to eq([@leader, @participant])
      end

      context "when ordering by role in settings" do
        let(:participant_type) { course.participant_types.first.sti_name }
        let!(:guest) do
          Fabricate(:event_participation, event: course, active: true,
            participant: Fabricate(:event_guest, first_name: "Bea", last_name: "Adams"),
            roles: [Fabricate(:event_role, type: participant_type)])
        end
        let!(:other_participant) do
          participation = create(participant_type.constantize).first
          update_person(participation, first_name: "Zoe", last_name: "Zeller")
          participation
        end

        before { allow(Settings.people).to receive_messages(default_sort: "role") }

        it "sorts based on role and name of people and guests" do
          get :index, params: {group_id: group, event_id: course.id, sort: :roles, sort_dir: :asc}
          expect(assigns(:participations)).to eq([@leader, guest, @participant, other_participant])
        end

        it "sorts based on role and name descending" do
          get :index, params: {group_id: group, event_id: course.id, sort: :roles, sort_dir: :desc}
          expect(assigns(:participations)).to eq([other_participant, @participant, guest, @leader])
        end
      end
    end

    it "participant can index other participants" do
      sign_in(@participant.person)
      get :index, params: {group_id: groups(:bottom_layer_one), event_id: course.id}
    end

    describe "oauth token access" do
      let(:top_leader) { people(:top_leader) }
      before { top_leader.confirm }

      let(:token) { Fabricate(:access_token, resource_owner_id: top_leader.id) }

      before do
        allow_any_instance_of(Authenticatable::Tokens).to receive(:oauth_token) { token }
        allow(token).to receive(:accessible?) { true }
      end

      it "indexes accessible with events scope" do
        allow(token).to receive(:acceptable?) { |scope| scope.to_s == "events" }
        get :index, params: {group_id: groups(:bottom_layer_one), event_id: course.id}
        is_expected.to render_template("index")
      end

      it "indexes accessible with api scope" do
        allow(token).to receive(:acceptable?) { |scope| scope.to_s == "api" }
        get :index, params: {group_id: groups(:bottom_layer_one), event_id: course.id}
        is_expected.to render_template("index")
      end
    end

    def create(*roles)
      roles.map do |role_class|
        role = Fabricate(:event_role, type: role_class.sti_name)
        Fabricate(:event_participation, event: course, roles: [role], active: true)
      end
    end

    def update_person(participation, attrs)
      participation.person.update!(attrs)
    end
  end

  context "GET show" do
    it "renders json" do
      get :show, params: {group_id: group.id, event_id: course.id, id: participation.id},
        format: :json
      json = JSON.parse(response.body).deep_symbolize_keys
      expect(json[:event_participations]).to have(1).items
    end

    context "for same event" do
      before do
        get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}
      end

      it "has two answers" do
        expect(assigns(:answers).size).to eq(2)
      end

      it "has application" do
        expect(assigns(:application)).to be_present
      end
    end

    context "answer order" do
      render_views

      it "renders answers ordered by question position" do
        course.questions[0].update!(question: "Chicken", position: 2)
        course.questions[1].update!(question: "Egg", position: 1)

        get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

        expect(response.body).to match(/Egg.*Chicken/m)
      end
    end

    context "answer visibility" do
      let(:cook_participation) { Fabricate(:event_participation, event: course) }
      let(:cook) { cook_participation.person }

      before do
        Fabricate(Event::Role::Cook.sti_name, participation: cook_participation)
        course.questions.first.update!(visible_role_types: [Event::Role::Cook.sti_name])
        sign_in(cook)
      end

      it "only assigns answers visible to the viewer's roles" do
        get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

        expect(assigns(:answers).map(&:question_id)).to eq [course.questions.first.id]
      end

      it "renders only answers visible to the viewer's roles as json" do
        get :show, params: {group_id: group.id, event_id: course.id, id: participation.id},
          format: :json

        answers = JSON.parse(response.body)["linked"]["event_answers"]
        expect(answers.pluck("answer")).to eq ["juhu"]
      end

      it "assigns all answers to a viewer with full access (e.g. group admin)" do
        sign_in(people(:top_leader))

        get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

        expect(assigns(:answers).size).to eq(2)
      end

      it "always assigns all answers to the participant viewing their own participation" do
        sign_in(participation.person)

        get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

        expect(assigns(:answers).size).to eq(2)
      end

      it "assigns all answers to a manager viewing the participation of their managed" do
        allow(FeatureGate).to receive(:enabled?).and_call_original
        allow(FeatureGate).to receive(:enabled?).with("people.people_managers").and_return(true)
        manager = Fabricate(:person)
        PeopleManager.create!(manager:, managed: participation.person)
        sign_in(manager)

        get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

        expect(assigns(:answers).size).to eq(2)
      end

      context "answers" do
        render_views
        let(:dom) { Capybara::Node::Simple.new(response.body) }

        context "rendering application answers" do
          let(:application_question) do
            Fabricate(:event_question, event: course, admin: false, question: "Shoe size?")
          end

          before do
            participation.answers.find_by!(question: application_question).update!(answer: "42")
          end

          it "shows an application answer to a role explicitly configured as visible" do
            application_question.update!(visible_role_types: [Event::Role::Cook.sti_name])

            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_text("Shoe size?")
            expect(dom).to have_text("42")
          end

          it "does not show an application answer to a role not configured as visible" do
            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_no_text("Shoe size?")
          end

          it "shows application answers to a viewer with full access, regardless of configuration" do
            sign_in(people(:top_leader))

            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_text("Shoe size?")
            expect(dom).to have_text("42")
          end

          it "always shows the participant their own application answer" do
            sign_in(participation.person)

            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_text("Shoe size?")
            expect(dom).to have_text("42")
          end
        end

        context "rendering admin answers" do
          let(:admin_question) do
            Fabricate(:event_question, event: course, admin: true, question: "Allergies?")
          end

          before do
            participation.answers.find_by!(question: admin_question).update!(answer: "Peanuts")
          end

          it "shows admin answers to a viewer with full access" do
            sign_in(people(:top_leader))

            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_text("Allergies?")
            expect(dom).to have_text("Peanuts")
          end

          it "shows an admin answer to a role explicitly configured as visible, even without show_full" do
            admin_question.update!(visible_role_types: [Event::Role::Cook.sti_name])

            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_text("Allergies?")
            expect(dom).to have_text("Peanuts")
          end

          it "does not show an admin answer to a role not configured as visible" do
            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_no_text("Allergies?")
          end

          it "does not show the participant their admin answer" do
            sign_in(participation.person)

            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_no_text("Allergies?")
          end

          it "shows the participant their own admin answer once made visible to their role" do
            Fabricate(Event::Role::Cook.sti_name, participation: participation)
            admin_question.update!(visible_role_types: [Event::Role::Cook.sti_name])
            sign_in(participation.person)

            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_text("Allergies?")
            expect(dom).to have_text("Peanuts")
          end
        end

        context "viewed by a role without show_details" do
          let(:application_question) do
            Fabricate(:event_question, event: course, admin: false, question: "Shoe size?")
          end
          let(:admin_question) do
            Fabricate(:event_question, event: course, admin: true, question: "Allergies?")
          end

          before do
            participation.answers.find_by!(question: application_question).update!(answer: "42")
            participation.answers.find_by!(question: admin_question).update!(answer: "Peanuts")
            participation.update!(additional_information: "Arrives late")

            treasurer_participation = Fabricate(:event_participation, event: course)
            Fabricate(Event::Role::Treasurer.sti_name, participation: treasurer_participation)
            sign_in(treasurer_participation.person)
          end

          it "shows application and admin answers configured as visible to the role" do
            treasurer = [Event::Role::Treasurer.sti_name]
            application_question.update!(visible_role_types: treasurer)
            admin_question.update!(visible_role_types: treasurer)

            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_text("42")
            expect(dom).to have_text("Peanuts")
          end

          it "shows no answers not configured as visible to the role" do
            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_no_text("Shoe size?")
            expect(dom).to have_no_text("Allergies?")
          end

          it "does not show the additional information" do
            get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

            expect(dom).to have_no_text("Arrives late")
          end
        end
      end
    end

    context "for other event of same group" do
      before do
        get :show, params: {group_id: group.id, event_id: other_course.id, id: participation.id}
      end

      it "has participation" do
        expect(assigns(:participation)).to eq(participation)
      end
    end

    context "for other event of other group" do
      let(:group) { groups(:bottom_layer_one) }
      let(:user) do
        Fabricate(Group::BottomLayer::Leader.sti_name.to_sym,
          group: groups(:bottom_layer_one)).person
      end
      let(:other_course) do
        other = Fabricate(:course, groups: [groups(:bottom_layer_two)], kind: course.kind)
        other.dates << Fabricate(:event_date, event: other, start_at: course.dates.first.start_at)
        other
      end

      context "on prio 2" do
        let(:participation) do
          p = Fabricate(:event_participation,
            event: other_course,
            application: Fabricate(:event_application,
              priority_2: course))
          p.answers.create!(question_id: course.questions[0].id, answer: "juhu")
          p.answers.create!(question_id: course.questions[1].id, answer: "blabla")
          p
        end

        before do
          get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}
        end

        it "has participation" do
          expect(response.status).to eq(200)
          expect(assigns(:participation)).to eq(participation)
        end
      end

      context "on waiting list" do
        let(:participation) do
          p = Fabricate(:event_participation,
            event: other_course,
            application: Fabricate(:event_application,
              waiting_list: true))
          p
        end

        before do
          get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}
        end

        it "has participation" do
          expect(response.status).to eq(200)
          expect(assigns(:participation)).to eq(participation)
        end
      end
    end

    context "simple event" do
      let(:simple_event) do
        simple_event = Fabricate(:event, groups: [group])
        simple_event.dates << Fabricate(:event_date, event: simple_event)
        simple_event
      end
      let(:participation) { Fabricate(:event_participation, event: simple_event) }

      it "renders without errors (regression for load_precondition_warnings error on nil kind)" do
        get :show, params: {group_id: group.id, event_id: simple_event.id, id: participation.id}
      end
    end

    context "with basic_permissions_only" do
      let(:group) { groups(:bottom_layer_one) }
      let(:user) { Fabricate(Group::BottomLayer::BasicPermissionsOnly.sti_name, group:).person }
      let(:participation) { Fabricate(:event_participation, event: course, participant: user) }
      let(:dom) { Capybara::Node::Simple.new(response.body) }

      render_views

      it "shows event sheet" do
        get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

        expect(dom).to have_css ".sheet.parent a.level.active", text: course.name
      end

      it "does not show group sheet" do
        get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}

        expect(dom).to have_no_css ".sheet.parent a.level.active", text: group.name
      end
    end
  end

  context "GET print" do
    render_views

    it "renders participation as pdf" do
      get :print, params: {group_id: group.id, event_id: course.id, id: participation.id},
        format: :pdf
      expect(response).to be_ok
    end
  end

  context "GET new" do
    context "for course with priorization" do
      before { get :new, params: {group_id: group.id, event_id: event.id} }

      let(:event) { course }

      it "builds participation with answers" do
        participation = assigns(:participation)
        expect(participation.application).to be_present
        expect(participation.application.priority_1).to eq(course)
        expect(participation.answers.size).to eq(2)
        expect(participation.person).to eq(user)
        expect(assigns(:priority_2s).collect(&:id)).to match_array([events(:top_course).id,
          other_course.id])
        expect(assigns(:alternatives).collect(&:id)).to match_array([events(:top_course).id,
          course.id, other_course.id])
      end
    end

    context "for event without application" do
      before { get :new, params: {group_id: group.id, event_id: event.id} }

      let(:event) do
        event = Fabricate(:event, groups: [group])
        event.questions << Fabricate(:event_question, event: event)
        event.questions << Fabricate(:event_question, event: event)
        event.dates << Fabricate(:event_date, event: event)
        event
      end

      it "builds participation with answers" do
        participation = assigns(:participation)
        expect(participation.application).to be_blank
        expect(participation.answers.size).to eq(2)
        expect(participation.person).to eq(user)
        expect(assigns(:priority_2s)).to be_nil
      end
    end

    context "for managed person" do
      let(:event) { course }
      let(:user) { Fabricate(:person) }
      let(:managed) { people(:bottom_member) }
      let!(:admin_question) { Fabricate(:event_question, event:, admin: true) }

      before do
        allow(FeatureGate).to receive(:enabled?).and_call_original
        allow(FeatureGate).to receive(:enabled?).with("people.people_managers").and_return(true)
        PeopleManager.create!(manager: user, managed:)
        event.questions.first.update!(visible_role_types: [Event::Role::Cook.sti_name])
      end

      it "assigns all non-admin answers" do
        get :new, params: {group_id: group.id, event_id: event.id,
                           event_participation: {person_id: managed.id}}

        expect(assigns(:participation).person).to eq(managed)
        expect(assigns(:answers).map(&:question)).to match_array(event.questions - [admin_question])
      end
    end

    context "guests" do
      render_views

      let(:event) do
        event = Fabricate(:event, groups: [group])
        event.dates << Fabricate(:event_date, event: event)
        event.guest_limit = 1
        event.save!
        event
      end

      context "allowed" do
        before { event.update(guest_limit: 1) }

        it "displays a button to add a guest" do
          get :new, params: {group_id: group.id, event_id: event.id}
          expect(response.body).to have_content("Anmelden und Gast hinzufügen (max. 1)")
        end
      end

      context "not allowed" do
        before { event.update(guest_limit: 0) }

        it "does not display button to add a guest" do
          get :new, params: {group_id: group.id, event_id: event.id}
          expect(response.body).not_to have_content("Gast hinzufügen")
        end
      end
    end

    context "unauthenticated" do
      before { sign_out(user) }

      context "event that does not support applications" do
        let(:event) { events(:top_event) }

        it "does not throw any exception (regression test for #16403)" do
          get :new, params: {group_id: group.id, event_id: event.id}
        end
      end

      context "event that supports applications" do
        let(:event) { course }

        it "is fine when event supports applications (regression test for #16403)" do
          get :new, params: {group_id: group.id, event_id: event.id}
        end
      end
    end
  end

  context "POST create" do
    let(:pending_dj_handlers) { Delayed::Job.all.pluck(:handler) }

    context "for current user" do
      let(:user) { people(:bottom_member) }
      let(:app1) { Fabricate(:person, email: "approver1@example.com") }
      let(:app2) { Fabricate(:person, email: "approver2@example.com") }

      before do
        # create two approvers for user
        Fabricate(Group::BottomLayer::Leader.name.to_sym, person: app1,
          group: groups(:bottom_layer_one))
        Fabricate(Group::BottomLayer::Leader.name.to_sym, person: app2,
          group: groups(:bottom_layer_one))

        user.qualifications << Fabricate(:qualification,
          qualification_kind: qualification_kinds(:sl))
      end

      it "creates pending confirmation and notification job for course" do
        expect do
          post :create, params: {group_id: group.id, event_id: course.id, event_participation: {}, send_email: true}
          expect(assigns(:participation)).to be_valid
        end.to change { Delayed::Job.count }.by(2)

        expect(pending_dj_handlers).to be_one { |h| h =~ /Event::ParticipationNotificationJob/ }
        expect(pending_dj_handlers).to be_one { |h| h =~ /Event::ParticipationConfirmationJob/ }

        expect(flash[:notice]).to be_nil
        expect(flash[:warning])
          # rubocop:todo Layout/LineLength
          .to include "Es wurde eine Voranmeldung für Teilnahme von <i>#{user}</i> in <i>Eventus</i> erstellt. Die Teilnahme ist noch nicht definitiv und muss von der Anlassverwaltung bestätigt werden."
        # rubocop:enable Layout/LineLength
      end

      it "creates pending confirmation with waiting list info" do
        course.update!(waiting_list: true, maximum_participants: 1, participant_count: 1)

        expect do
          post :create, params: {group_id: group.id, event_id: course.id, event_participation: {}, send_email: true}
          expect(assigns(:participation)).to be_valid
        end.to change { Delayed::Job.count }.by(2)

        expect(pending_dj_handlers).to be_one { |h| h =~ /Event::ParticipationNotificationJob/ }
        expect(pending_dj_handlers).to be_one { |h| h =~ /Event::ParticipationConfirmationJob/ }

        expect(flash[:notice]).to be_nil
        expect(flash[:warning])
          # rubocop:todo Layout/LineLength
          .to include "Es wurde eine Voranmeldung für Teilnahme von <i>#{user}</i> in <i>Eventus</i> erstellt. Die Teilnahme ist noch nicht definitiv und muss von der Anlassverwaltung bestätigt werden."
        # rubocop:enable Layout/LineLength
        expect(flash[:alert]).to include "Es sind derzeit alle Plätze belegt, die Anmeldung ist auf der Warteliste."
      end

      it "without waiting list directly assigns place and creates confirmation" do
        course.update!(waiting_list: false, maximum_participants: 2, participant_count: 1, automatic_assignment: true)

        expect do
          post :create, params: {group_id: group.id, event_id: course.id, event_participation: {}, send_email: true}
          expect(assigns(:participation)).to be_valid
        end.to change { Delayed::Job.count } # .by(2)

        expect(pending_dj_handlers).to be_one { |h| h =~ /Event::ParticipationNotificationJob/ }
        expect(pending_dj_handlers).to be_one { |h| h =~ /Event::ParticipationConfirmationJob/ }

        expect(flash[:notice])
          # rubocop:todo Layout/LineLength
          .to include "Teilnahme von <i>#{user}</i> in <i>Eventus</i> wurde erfolgreich erstellt. Bitte überprüfe die Kontaktdaten und passe diese gegebenenfalls an."
        # rubocop:enable Layout/LineLength
        expect(flash[:warning]).to be_nil
      end

      it "does not create pending confirmation job for course when send_email is not checked" do
        allow(controller).to receive(:current_user_interested_in_mail?).and_return(false)
        expect do
          post :create, params: {group_id: group.id, event_id: course.id, event_participation: {}}
        end.not_to change { Delayed::Job.where("handler LIKE '%Event::ParticipationConfirmationJob%'").count }
      end

      it "does create pending confirmation job if send_email is checked but user not interested in email" do
        allow(controller).to receive(:current_user_interested_in_mail?).and_return(false)
        expect do
          post :create, params: {group_id: group.id, event_id: course.id, event_participation: {}, send_email: true}
        end.to change { Delayed::Job.where("handler LIKE '%Event::ParticipationConfirmationJob%'").count }.by(1)
      end

      it "creates non-active participant role for course events" do
        groups(:top_layer).update_column(:require_person_add_requests, true)
        post :create, params: {group_id: group.id, event_id: course.id, event_participation: {}}

        participation = assigns(:participation)
        expect(participation).to be_valid
        expect(participation).not_to be_active
        expect(participation.roles.size).to eq(1)
        role = participation.roles.first
        expect(role).to be_kind_of(Event::Course::Role::Participant)
        expect(role.participation).to eq participation.model

        expect(course.reload.applicant_count).to eq 1
        expect(course.teamer_count).to eq 0
        expect(course.participant_count).to eq 0

        expect(participation.application).to be_present

        expect(flash[:notice]).to be_nil
        expect(flash[:warning])
          # rubocop:todo Layout/LineLength
          .to include "Es wurde eine Voranmeldung für Teilnahme von <i>#{user}</i> in <i>Eventus</i> erstellt. Die Teilnahme ist noch nicht definitiv und muss von der Anlassverwaltung bestätigt werden."
        # rubocop:enable Layout/LineLength
      end

      it "creates specific non-active participant role for course events" do
        class TestParticipant < Event::Course::Role::Participant; end
        Event::Course.role_types << TestParticipant
        post :create, params: {
          group_id: group.id,
          event_id: course.id,
          event_participation: {},
          event_role: {type: "TestParticipant"}
        }
        Event::Course.role_types -= [TestParticipant]
        participation = assigns(:participation)
        expect(participation).to be_valid
        expect(participation).not_to be_active
        expect(participation.roles.size).to eq(1)
        role = participation.roles.first
        expect(role).to be_kind_of(TestParticipant)

        expect(flash[:notice]).to be_nil
        expect(flash[:warning])
          # rubocop:todo Layout/LineLength
          .to include "Es wurde eine Voranmeldung für Teilnahme von <i>#{user}</i> in <i>Eventus</i> erstellt. Die Teilnahme ist noch nicht definitiv und muss von der Anlassverwaltung bestätigt werden."
        # rubocop:enable Layout/LineLength
      end

      it "creates new participation with application" do
        post :create, params: {group_id: group.id, event_id: course.id,
                               event_participation: {
                                 application_attributes: {priority_2_id: other_course.id}
                               }}

        participation = assigns(:participation)
        application = participation.application
        expect(participation).to be_valid
        expect(participation).not_to be_active
        expect(participation.roles.size).to eq(1)
        role = participation.roles.first
        expect(role).to be_kind_of(Event::Course::Role::Participant)
        expect(role.participation).to eq participation.model

        expect(course.reload.applicant_count).to eq 1
        expect(course.teamer_count).to eq 0
        expect(course.participant_count).to eq 0

        expect(application).to be_present
        expect(application.priority_2_id).to eq other_course.id

        expect(flash[:notice]).to be_nil
        expect(flash[:warning])
          # rubocop:todo Layout/LineLength
          .to include "Es wurde eine Voranmeldung für Teilnahme von <i>#{user}</i> in <i>Eventus</i> erstellt. Die Teilnahme ist noch nicht definitiv und muss von der Anlassverwaltung bestätigt werden."
        # rubocop:enable Layout/LineLength
      end

      it "creates new participation with all answers" do
        post :create,
          params: {
            group_id: group.id,
            event_id: course.id,
            event_participation: {
              answers: {
                1 => {question_id: course.questions.first.id, answer: "Bla"}
              }
            }
          }

        participation = assigns(:participation)
        expect(participation.answers.size).to eq(2)
      end

      it "fails if required answers are missing" do
        expect_any_instance_of(described_class).not_to receive(:set_success_notice)
        course.questions.first.update!(required: true)

        post :create,
          params: {
            group_id: group.id,
            event_id: course.id,
            event_participation: {
              answers: {
                1 => {question_id: course.questions.first.id, answer: ""}
              }
            }
          }

        expect(response).to render_template("new")
        expect(flash[:notice]).to be_nil
        expect(flash[:warning]).to be_nil
      end

      it "preserves given answers on create when required answer is missing" do
        course.questions.first.update!(required: true)
        second_question = course.questions.second

        post :create,
          params: {
            group_id: group.id,
            event_id: course.id,
            event_participation: {
              answers_attributes: {
                "0" => {question_id: course.questions.first.id, answer: ""},
                "1" => {question_id: second_question.id, answer: "meine Antwort"}
              }
            }
          }

        expect(response).to render_template("new")
        answers = assigns(:answers)
        given_answer = answers.find { |a| a.question_id == second_question.id }
        expect(given_answer.answer).to eq("meine Antwort")
      end

      it "fails for invalid event role" do
        expect do
          post :create, params: {
            group_id: group.id,
            event_id: course.id,
            event_participation: {},
            event_role: {type: "DummyParticipant"}
          }
        end.to raise_error(ActiveRecord::RecordNotFound)
      end

      context "without event kinds" do
        before do
          course.update_column(:kind_id, nil)
        end

        it "does not check preconditions" do
          expect do
            post :create, params: {group_id: group.id, event_id: course.id,
                                   event_participation: {}}
          end.to change { Event::Participation.count }.by(1)
        end
      end

      it "stores additional information" do
        post :create, params: {group_id: group.id, event_id: course.id,
                               event_participation: {additional_information: "Vegetarier"}}

        expect(assigns(:participation)).to be_valid
        expect(assigns(:participation).additional_information).to eq("Vegetarier")
      end

      it "can handle wide unicode characters (esp. emoji)" do
        post :create, params: {group_id: group.id, event_id: course.id,
                               event_participation: {additional_information: "Vegetarier😝"}}

        expect(assigns(:participation)).to be_valid
        expect(assigns(:participation).additional_information).to eq("Vegetarier😝")
      end

      context "when the add_another guest button is clicked" do
        it "persists the participation and redirects to the guest form" do
          post :create, params: {group_id: group.id, event_id: course.id, event_participation: {}, add_another: true}
          participation = assigns(:participation)
          expect(participation).to be_valid
          expect(participation).to be_persisted
          is_expected.to redirect_to new_group_event_guest_path(group, course, participation)
        end
      end
    end

    context "other user" do
      let(:user) { people(:top_leader) }
      let(:bottom_member) { people(:bottom_member) }
      let(:participation) { assigns(:participation) }

      it "top leader can create participation for bottom member" do
        post :create, params: {group_id: group.id, event_id: course.id,
                               event_participation: {person_id: bottom_member.id}}
        expect(participation).to be_present
        expect(participation).to be_valid
        expect(participation).to be_persisted
        expect(participation).to be_active
        expect(participation.roles.pluck(:type)).to eq([Event::Course::Role::Participant.sti_name])
        is_expected.to redirect_to group_event_participation_path(group, course, participation)

        expect(flash[:notice])
          .to include "Teilnahme von <i>Bottom Member</i> in <i>Eventus</i> wurde erfolgreich erstellt."
      end

      it "creates person add request if required" do
        bottom_member.event_participations.destroy_all
        course = Fabricate(:course, groups: [groups(:bottom_layer_two)])
        user = Fabricate(Group::BottomLayer::Leader.name, group: groups(:bottom_layer_two)).person
        sign_in(user)
        groups(:bottom_layer_one).update_column(:require_person_add_requests, true)

        post :create, params: {group_id: group.id, event_id: course.id,
                               event_participation: {person_id: bottom_member.id}}

        is_expected.to redirect_to(group_event_participations_path(group, course))
        expect(flash[:alert]).to match(/versendet/)

        expect(bottom_member.reload.add_requests.count).to eq(1)
        expect(bottom_member.event_participations.count).to eq(0)
      end

      it "bottom member can not create participation for top leader" do
        sign_in(bottom_member)
        expect do
          post :create, params: {group_id: group.id, event_id: course.id,
                                 event_participation: {person_id: user.id}}
        end.to raise_error(CanCan::AccessDenied)
      end
    end

    context "confirmation mails" do
      let(:user) { people(:bottom_member) }

      context "as manager" do
        before do
          PeopleManager.create!(manager_id: people(:top_leader).id, managed_id: user.id)
          course.update!(waiting_list: false, maximum_participants: 2, participant_count: 1, automatic_assignment: true)
        end

        it "sends confirmation mail when registering child" do
          expect do
            post :create, params: {group_id: group.id, event_id: course.id, event_participation: {person_id: user.id}}
            expect(assigns(:participation)).to be_valid
          end.to change { Delayed::Job.count }

          expect(pending_dj_handlers).to be_one { |h| h =~ /Event::ParticipationNotificationJob/ }
          expect(pending_dj_handlers).to be_one { |h| h =~ /Event::ParticipationConfirmationJob/ }

          expect(flash[:notice])
            .to include "Teilnahme von <i>#{user}</i> in <i>Eventus</i> " \
              "wurde erfolgreich erstellt. Bitte überprüfe die Kontaktdaten und passe diese gegebenenfalls an."
          expect(flash[:warning]).to be_nil
        end
      end

      context "as child" do
        before do
          sign_in(user)
          Fabricate(:role, type: Group::TopGroup::Leader.sti_name, person: user, group: groups(:top_group))
          PeopleManager.create!(manager_id: people(:top_leader).id, managed_id: user.id)
          course.update!(waiting_list: false, maximum_participants: 2, participant_count: 1, automatic_assignment: true)
        end

        it "sends confirmation mail to manager when child does not have email" do
          user.update!(email: nil)

          expect do
            post :create, params: {group_id: group.id, event_id: course.id, event_participation: {person_id: user.id}}
            expect(assigns(:participation)).to be_valid
          end.to change { Delayed::Job.count }

          expect(pending_dj_handlers).to be_one { |h| h =~ /Event::ParticipationNotificationJob/ }
          expect(pending_dj_handlers).to be_one { |h| h =~ /Event::ParticipationConfirmationJob/ }

          expect(flash[:notice])
            .to include "Teilnahme von <i>#{user}</i> in <i>Eventus</i> wurde erfolgreich erstellt. " \
              "Bitte überprüfe die Kontaktdaten und passe diese gegebenenfalls an."
          expect(flash[:warning]).to be_nil
        end
      end
    end
  end

  context "PUT update" do
    let(:event) { events(:top_event) }
    let(:user) { people(:top_leader) }
    let(:q1) { Fabricate(:event_question, event: event, required: true) }
    let(:q2) { Fabricate(:event_question, event: event, required: false) }
    let!(:existing) do
      p = Fabricate(:event_participation, event: event, participant: user)
      p.answers.find_by(question_id: q1.id).update!(answer: "Ja")
      p.answers.find_by(question_id: q2.id).update!(answer: "alte Antwort")
      p
    end

    before { sign_in(user) }

    it "preserves changed answers when required answer is cleared" do
      a1 = existing.answers.find_by(question_id: q1.id)
      a2 = existing.answers.find_by(question_id: q2.id)

      put :update,
        params: {
          group_id: event.groups.first.id,
          event_id: event.id,
          id: existing.id,
          event_participation: {
            answers_attributes: {
              "0" => {id: a1.id, question_id: q1.id, answer: ""},
              "1" => {id: a2.id, question_id: q2.id, answer: "neue Antwort"}
            }
          }
        }

      expect(response).to render_template("edit")
      answers = assigns(:answers)
      changed_answer = answers.find { |a| a.question_id == q2.id }
      expect(changed_answer.answer).to eq("neue Antwort")
    end
  end

  context "DELETE destroy" do
    it "redirects to application market" do
      delete :destroy, params: {group_id: group.id, event_id: course.id, id: participation.id}

      is_expected.to redirect_to group_event_application_market_index_path(group, course)
      expect(flash[:notice]).to match(/Anmeldung/)
      expect(Delayed::Job.where("handler LIKE ?", "%CancelApplicationJob%")).not_to exist
    end

    it "redirects to event show if own participation" do
      participation.update_column(:participant_id, user.id)
      delete :destroy, params: {group_id: group.id, event_id: course.id, id: participation.id}

      is_expected.to redirect_to group_event_path(group, course)
      expect(Delayed::Job.where("handler LIKE ?", "%CancelApplicationJob%")).to exist
    end

    context "for managed participation" do
      let(:managed) { Fabricate(:person) }
      let!(:manager_relation) { PeopleManager.create(manager: people(:top_leader), managed: managed) }

      let(:participation) do
        Fabricate(:event_participation,
          event: course,
          participant: managed,
          active: true)
      end

      it "rediects to event#show" do
        delete :destroy, params: {group_id: group.id,
                                  event_id: course.id,
                                  id: participation.id}

        expect(response).to have_http_status(303)
        expect(response).to redirect_to(group_event_path(group, course))
      end
    end
  end

  context "preconditions" do
    before { user.qualifications.first.destroy }

    context "GET show" do
      context "for participant" do
        before do
          Fabricate(:event_role, type: Event::Course::Role::Participant.sti_name,
            participation: participation)
        end

        before do
          get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}
        end

        let(:warnings) { assigns(:precondition_warnings) }

        it "assigns precondition_warnings" do
          expect(warnings[0]).to match(/Vorbedingungen.*nicht erfüllt/)
          expect(warnings[1]).to match(/Folgende Qualifikationen fehlen oder sind abgelaufen: Group Lead/)
        end
      end

      context "for leader" do
        before do
          Fabricate(:event_role, type: Event::Role::Leader.sti_name,
            participation: participation)
        end

        before do
          get :show, params: {group_id: group.id, event_id: course.id, id: participation.id}
        end

        let(:warnings) { assigns(:precondition_warnings) }

        it "does not assign precondition_warnings" do
          expect(warnings).to be_nil
        end
      end
    end

    context "GET new" do
      before { get :new, params: {group_id: group.id, event_id: course.id} }

      it "sets answers instance variable" do
        expect(assigns(:answers)).to have(2).item
      end

      it "allows the user to apply" do
        is_expected.to_not redirect_to group_event_path(group, course)
      end

      it "displays flash message" do
        expect(flash[:alert].last).to match(/Folgende Qualifikationen fehlen oder sind abgelaufen: Group Lead/)
      end
    end

    context "POST create" do
      before { post :create, params: {group_id: group.id, event_id: course.id} }

      let(:participation) { assigns(:participation) }

      it "allows the user to apply" do
        expect(participation).to be_present
        expect(participation.persisted?).to be_truthy
      end

      it "does not display a flash message" do
        expect(flash[:alert]).to be_blank
      end
    end
  end

  context "required answers" do
    before do
      course.participations.destroy_all
      course.update!(requires_approval: false)
    end

    def make_request(person, answer, other_person_id = nil)
      question = course.questions.create!(question: "dummy", required: true)
      sign_in(person)

      attrs = {answers_attributes: {
        "0" => {"question_id" => question.id, "answer" => answer}
      }}
      attrs[:person_id] = other_person_id if other_person_id

      post :create, params: {
        group_id: course.groups.first.id,
        event_id: course.id,
        event_participation: attrs
      }
      assigns(:participation)
    end

    it "top_leader can create other participation without supplying required answer" do
      expect(make_request(people(:top_leader), "", people(:bottom_member).id)).to be_valid
    end

    it "top_leader cannot create own participation without supplying required answer" do
      expect(make_request(people(:top_leader), "")).not_to be_valid
    end

    it "bottom_member cannot create without supplying required answer" do
      expect(make_request(people(:bottom_member), "")).not_to be_valid
    end

    it "bottom_member can create when supplying required answer" do
      expect(make_request(people(:bottom_member), "dummy")).to be_valid
    end

    context "with people_manager active" do
      before do
        allow_any_instance_of(FeatureGate).to receive(:enabled?).and_return(false)
        allow_any_instance_of(FeatureGate).to receive(:enabled?).with("people.people_managers").and_return(true)
      end

      it "top_leader cannot create child without supplying required answer" do
        PeopleManager.create!(manager_id: people(:top_leader).id, managed_id: people(:bottom_member).id)

        expect(make_request(people(:top_leader), "", people(:bottom_member).id)).not_to be_valid
      end

      it "manager without event permissions sees the required answer to supply for their child" do
        manager = Fabricate(:person)
        PeopleManager.create!(manager:, managed: people(:bottom_member))

        make_request(manager, "", people(:bottom_member).id)

        expect(assigns(:answers).map(&:question).map(&:question)).to include("dummy")
      end
    end
  end

  context "mandatory single checkbox answer" do
    let(:event) { events(:top_event) }
    let(:person) { people(:bottom_member) }

    let!(:question) do
      event.questions.create!(
        question: "Terms and Conditions? Do you speak it?",
        choices: "yep",
        required: true
      )
    end

    before do
      sign_in(person)
    end

    it "bottom_member cannot create without supplying required answer" do
      post :create, params: {group_id: event.groups.first.id, event_id: event.id,
                             event_participation: {}} # <- look ma, no answer!

      expect(assigns(:participation)).not_to be_valid
    end

    it "bottom_member can create when supplying required answer" do
      post :create, params: {group_id: event.groups.first.id, event_id: event.id,
                             event_participation: {answers_attributes: {
                               "0" => {"question_id" => question.id, "answer" => "yep"}
                             }}}

      expect(assigns(:participation)).to be_valid
    end
  end

  context "multiple choice answers" do
    let(:event) { events(:top_event) }
    let(:question) { event_questions(:top_ov) }

    before do
      question.update_attribute(:multiple_choices, true)
      event.questions << question
    end

    context "POST #create" do
      let(:answers_attributes) { {"0" => {"question_id" => question.id, "answer" => %w[1 2]}} }

      it "handles multiple choice answers" do
        post :create, params: {
          group_id: event.groups.first.id,
          event_id: event.id,
          event_participation: {answers_attributes: answers_attributes}
        }
        expect(assigns(:participation).answers.first.answer).to eq "GA, Halbtax"
      end
    end

    context "PUT #update" do
      let!(:participation) { Fabricate(:event_participation, event: event, person: user) }
      let(:answer) { participation.answers.where(question_id: question.id).first }
      let(:answers_attributes) do
        {"0" => {"question_id" => question.id, "answer" => ["0"], :id => answer.id}}
      end

      before do
        answer.answer = "GA, Halbtax"
        answer.save!
      end

      it "handles resetting of multiple choice answers" do
        expect(participation.reload.answers.first.answer).to eq "GA, Halbtax"
        put :update, params: {
          group_id: event.groups.first.id,
          event_id: event.id,
          id: participation.id,
          event_participation: {answers_attributes: answers_attributes}
        }
        expect(participation.reload.answers.first.answer).to be_nil
      end
    end
  end

  context "table_displays" do
    render_views
    let(:dom) { Capybara::Node::Simple.new(response.body) }
    let(:top_leader) { people(:top_leader) }
    let(:course) { events(:top_course) }
    let(:participation) { event_participations(:top) }
    let(:question) { event_questions(:top_ov) }

    let!(:registered_columns) { TableDisplay.table_display_columns.clone }
    let!(:registered_multi_columns) { TableDisplay.multi_columns.clone }

    before do
      TableDisplay.table_display_columns = {}
      TableDisplay.multi_columns = {}
      sign_in(top_leader)
    end

    after do
      TableDisplay.table_display_columns = registered_columns
      TableDisplay.multi_columns = registered_multi_columns
    end

    it "GET#index lists extra person column" do
      TableDisplay.register_column(Event::Participation, TableDisplays::PolymorphicPublicColumn, "participant.gender")
      table_display = top_leader.table_display_for(Event::Participation)
      table_display.selected = %w[participant.gender]
      table_display.save!

      get :index, params: {group_id: group.id, event_id: course.id}
      expect(dom).to have_checked_field "Geschlecht"
      expect(dom.find("table tbody tr")).to have_content "unbekannt"
    end

    it "GET#index lists extra event application question" do
      TableDisplay.register_multi_column(Event::Participation, TableDisplays::Event::Participations::QuestionColumn)
      table_display = top_leader.table_display_for(Event::Participation)
      table_display.selected = %W[event_question_#{question.id}]
      table_display.save!
      participation.answers.create!(question: question, answer: "GA")

      get :index, params: {group_id: group.id, event_id: course.id}
      expect(dom).to have_checked_field "GA oder Halbtax?"
      expect(dom.find("table tbody tr")).to have_content "GA"
    end

    it "GET#index handles missing event application answer gracefully" do
      TableDisplay.register_multi_column(Event::Participation, TableDisplays::Event::Participations::QuestionColumn)
      table_display = top_leader.table_display_for(Event::Participation)
      table_display.selected = %W[event_question_#{question.id}]
      table_display.save!

      get :index, params: {group_id: group.id, event_id: course.id}
      expect(dom).to have_checked_field "GA oder Halbtax?"
      # successfully renders, even though no answer is present in the database
    end

    describe "preloading" do
      it "GET#index preloads answers and person" do
        expect {
          get :index, params: {group_id: group.id, event_id: course.id}
          participation = assigns(:participations).first
          expect(participation.answers).to be_loaded
          expect(participation.person.phone_numbers).to be_loaded
        }.to make(66).db_queries
      end

      it "GET#index still preloads when sorting" do
        expect {
          get :index, params: {group_id: group.id, event_id: course.id, sort: "last_name"}
          participation = assigns(:participations).first
          expect(participation.answers).to be_loaded
          expect(participation.person.phone_numbers).to be_loaded
        }.to make(63).db_queries
      end

      it "GET#index increases query count by a bounded amount when a question column is added" do
        baseline = QueryHelpers.count_queries do
          get :index, params: {group_id: group.id, event_id: course.id}
        end.count

        TableDisplay.register_multi_column(Event::Participation, TableDisplays::Event::Participations::QuestionColumn)
        table_display = top_leader.table_display_for(Event::Participation)
        table_display.selected = %W[event_question_#{question.id}]
        table_display.save!

        with_column = QueryHelpers.count_queries do
          get :index, params: {group_id: group.id, event_id: course.id}
        end.count

        expect(with_column - baseline).to be_between(21, 22) # 21 for single spec, 22 when run in suite
      end
    end

    it "GET#index exports to csv using TableDisplay" do
      get :index, params: {group_id: group.id, event_id: course.id, selection: true}, format: :csv
      expect(flash[:notice]).to include(
        "Export wird im Hintergrund gestartet und kann nach Fertigstellung " \
        'auf der Übersicht "Exporte und Aufgaben"'
      )
      expect(Delayed::Job.last.payload_object.send(:exporter))
        .to eq Export::Tabular::Event::Participations::TableDisplays
    end
  end

  context "table_displays as configured in the core" do
    render_views
    let(:dom) { Capybara::Node::Simple.new(response.body) }
    let(:course) { Fabricate(:course, groups: [groups(:bottom_layer_two)], participations_visible: true) }
    let(:group) { Fabricate(Group::TopGroup.name, parent: groups(:top_group)) }
    let(:user) { Fabricate(:person) }
    let!(:role) { Fabricate(Group::BottomLayer::Leader.name, person: user, group: groups(:bottom_layer_one)) }
    let!(:participation) { Fabricate(:event_participation, participant: user, event: course, active: true) }
    let(:other_person) { Fabricate(:person, birthday: Date.new(2003, 0o3, 0o3), company_name: "Puzzle ITC Test") }
    let!(:other_role) { Fabricate(Group::TopGroup::Member.name, person: other_person, group: group) }
    let!(:other_participation) {
      Fabricate(:event_participation, participant: other_person, event: course, active: true)
    }
    let!(:other_event_role) { Fabricate(Event::Course::Role::Participant.name, participation: other_participation) }

    before { sign_in(user.reload) }

    context "with show_details permission" do
      let!(:role2) { Fabricate(Group::TopLayer::TopAdmin.name, person: user, group: groups(:top_layer)) }
      let!(:event_role) { Fabricate(Event::Course::Role::Participant.name, participation: participation) }

      it "GET#index lists extra public column" do
        user.table_display_for(Event::Participation).update!(selected: %w[participant.company_name])

        get :index, params: {group_id: group.id, event_id: course.id}
        expect(dom).to have_checked_field "Firmenname"
        expect(dom.find("table tbody")).to have_content "Puzzle ITC Test"
      end

      it "GET#index lists extra show_full column" do
        user.table_display_for(Event::Participation).update!(selected: %w[participant.birthday])

        get :index, params: {group_id: group.id, event_id: course.id}
        expect(dom).to have_checked_field "Geburtstag"
        expect(dom.find("table tbody")).to have_content "03.03.2003"
      end
    end

    context "without show_details permission" do
      let!(:event_role) { Fabricate(Event::Course::Role::Participant.name, participation: participation) }

      it "GET#index lists extra public column" do
        user.table_display_for(Event::Participation).update!(selected: %w[participant.company_name])

        get :index, params: {group_id: group.id, event_id: course.id}
        expect(dom).to have_checked_field "Firmenname"
        expect(dom.find("table tbody")).to have_content "Puzzle ITC Test"
      end

      it "GET#index lists extra show_full column, but does not expose data" do
        user.table_display_for(Event::Participation).update!(selected: %w[participant.birthday])

        get :index, params: {group_id: group.id, event_id: course.id}
        expect(dom).to have_checked_field "Geburtstag"
        expect(dom.find("table tbody")).not_to have_content "03.03.2003"
      end
    end

    context "as event leader" do
      let!(:event_role) { Fabricate(Event::Role::Leader.name, participation: participation) }

      it "GET#index lists extra public column" do
        user.table_display_for(Event::Participation).update!(selected: %w[participant.company_name])

        get :index, params: {group_id: group.id, event_id: course.id}
        expect(dom).to have_checked_field "Firmenname"
        expect(dom.find("table tbody")).to have_content "Puzzle ITC Test"
      end

      it "GET#index lists extra show_full column" do
        user.table_display_for(Event::Participation).update!(selected: %w[participant.birthday])

        get :index, params: {group_id: group.id, event_id: course.id}
        expect(dom).to have_checked_field "Geburtstag"
        expect(dom.find("table tbody")).to have_content "03.03.2003"
      end
    end

    context "new" do
      before { sign_in(user) }

      context "with for_someone_else" do
        it "renders only one hidden participant_id field" do
          get :new,
            params: {
              group_id: group.id, event_id: course.id, for_someone_else: true,
              event_role: {type: Event::Course::Role::Participant.sti_name},
              event_participation: {person_id: user.id}
            }

          input = dom.find_css('input[type="hidden"][name="event_participation[participant_id]"]')
          expect(input.size).to eq(1)
        end
      end

      context "without for_someone_else" do
        it "renders only one hidden participant_id field" do
          get :new,
            params: {
              group_id: group.id, event_id: course.id, for_someone_else: false,
              event_role: {
                type: Event::Course::Role::Participant.sti_name
              },
              event_participation: {person_id: user.id}
            }

          input = dom.find_css('input[type="hidden"][name="event_participation[participant_id]"]')
          expect(input.size).to eq(1)
        end
      end
    end
  end
end
