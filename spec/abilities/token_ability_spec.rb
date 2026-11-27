# frozen_string_literal: true

#  Copyright (c) 2018, Pfadibewegung Schliessen. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe TokenAbility do
  subject { ability }

  let(:ability) { TokenAbility.new(token) }

  describe :identifier do
    let(:token) { service_tokens(:rejected_top_layer_token) }

    it "has unique identifier" do
      expect(ability.identifier).to eq "token-#{token.id}"
    end
  end

  describe :people do
    let(:token) { service_tokens(:rejected_top_layer_token) }

    context "layer_read" do
      before do
        token.update!(people: true, permission: :layer_read)
      end

      it "may index people" do
        is_expected.to be_able_to(:index, Person)
      end

      it "may show on layer person" do
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.to be_able_to(:show, person)
      end

      it "may show_full on layer person" do
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.to be_able_to(:show_full, person)
      end

      it "may not write layer person" do
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.not_to be_able_to(:update, person)
      end

      it "may not index layer people if disabled" do
        token.update!(people: false)
        is_expected.not_to be_able_to(:index_people, token.layer)
      end

      it "may not show layer person if disabled" do
        token.update!(people: false)
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.not_to be_able_to(:show, person)
      end

      it "may show but not write person in subgroup" do
        person = Fabricate(Group::TopGroup::Member.name.to_sym, group: groups(:top_group)).person
        is_expected.to be_able_to(:show, person)
        is_expected.not_to be_able_to(:update, person)
      end

      it "may not show nor write person in sublayer" do
        person = Fabricate(Group::BottomLayer::Member.name.to_sym, group: groups(:bottom_layer_one)).person
        is_expected.not_to be_able_to(:show, person)
        is_expected.not_to be_able_to(:update, person)
      end
    end

    context "layer_full" do
      before do
        token.update!(people: true, permission: :layer_full)
      end

      it "may index people" do
        is_expected.to be_able_to(:index, Person)
      end

      it "may show on layer person" do
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.to be_able_to(:show, person)
      end

      it "may show_full on layer person" do
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.to be_able_to(:show_full, person)
      end

      it "may write layer person" do
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.to be_able_to(:update, person)
      end

      it "may not index layer people if disabled" do
        token.update!(people: false)
        is_expected.not_to be_able_to(:index_people, token.layer)
      end

      it "may not show or write layer person if disabled" do
        token.update!(people: false)
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.not_to be_able_to(:show, person)
        is_expected.not_to be_able_to(:update, person)
      end

      it "may index people on subgroup" do
        is_expected.to be_able_to(:index_people, groups(:top_group))
      end

      it "may show and write person in subgroup" do
        person = Fabricate(Group::TopGroup::Member.name.to_sym, group: groups(:top_group)).person
        is_expected.to be_able_to(:show, person)
        is_expected.to be_able_to(:update, person)
      end

      it "may not show nor write person in sublayer" do
        person = Fabricate(Group::BottomLayer::Member.name.to_sym, group: groups(:bottom_layer_one)).person
        is_expected.not_to be_able_to(:show, person)
        is_expected.not_to be_able_to(:update, person)
      end
    end

    context "layer_and_below_read" do
      before do
        token.update!(people: true, permission: :layer_and_below_read)
      end

      it "may index people" do
        is_expected.to be_able_to(:index, Person)
      end

      it "may only show on layer person" do
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.to be_able_to(:show, person)
        is_expected.not_to be_able_to(:update, person)
      end

      it "may show_full on layer person" do
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.to be_able_to(:show_full, person)
      end

      it "may not index layer people if disabled" do
        token.update!(people: false)
        is_expected.not_to be_able_to(:index_people, token.layer)
      end

      it "may not show person if disabled" do
        token.update!(people: false)
        Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
      end

      it "may index people on subgroup" do
        token.update!(people: false)
        is_expected.not_to be_able_to(:index_people, groups(:top_group))
      end

      it "may not index people on subgroup if disabled" do
        token.update!(people: false)
        is_expected.not_to be_able_to(:index_people, groups(:top_group))
      end

      it "may show but not write person in subgroup" do
        person = Fabricate(Group::TopGroup::Member.name.to_sym, group: groups(:top_group)).person
        is_expected.to be_able_to(:show, person)
        is_expected.not_to be_able_to(:update, person)
      end
    end

    context "layer_and_below_full" do
      before do
        token.update!(people: true, permission: :layer_and_below_full)
      end

      it "may index people" do
        is_expected.to be_able_to(:index, Person)
      end

      it "may show and write on layer person" do
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.to be_able_to(:show, person)
        is_expected.to be_able_to(:update, person)
      end

      it "may show_full on layer person" do
        person = Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
        is_expected.to be_able_to(:show_full, person)
      end

      it "may not index layer people if disabled" do
        token.update!(people: false)
        is_expected.not_to be_able_to(:index_people, token.layer)
      end

      it "may not show person if disabled" do
        token.update!(people: false)
        Fabricate(Group::TopLayer::TopAdmin.name.to_sym, group: token.layer).person
      end

      it "may index people on subgroup" do
        token.update!(people: false)
        is_expected.not_to be_able_to(:index_people, groups(:top_group))
      end

      it "may not index people on subgroup if disabled" do
        token.update!(people: false)
        is_expected.not_to be_able_to(:index_people, groups(:top_group))
      end

      it "may show and write person in subgroup" do
        person = Fabricate(Group::TopGroup::Member.name.to_sym, group: groups(:top_group)).person
        is_expected.to be_able_to(:show, person)
        is_expected.to be_able_to(:update, person)
      end

      it "may not show nor write person in subgroup if disabled" do
        token.update!(people: false)
        person = Fabricate(Group::TopGroup::Member.name.to_sym, group: groups(:top_group)).person
        is_expected.not_to be_able_to(:show, person)
        is_expected.not_to be_able_to(:update, person)
      end
    end
  end

  describe :events do
    let(:token) { service_tokens(:rejected_top_layer_token) }

    before do
      token.update(events: true)
    end

    context "authorized" do
      it "may index" do
        is_expected.to be_able_to(:list_available, Event)
      end

      it "may show on group" do
        event = Fabricate(:event, groups: [token.layer])
        is_expected.to be_able_to(:show, event)
      end

      it "may show in subgroup" do
        event = Fabricate(:event, groups: [groups(:top_group)])
        is_expected.to be_able_to(:show, event)
      end
    end

    context "unauthorized" do
      it "may not permit any write actions" do
        event = Fabricate(:event, groups: [token.layer])
        is_expected.not_to be_able_to(:create, event)
        is_expected.not_to be_able_to(:update, event)
      end

      it "may not index if disabled" do
        token.update(events: false)
        is_expected.not_to be_able_to(:index_events, token.layer)
        is_expected.not_to be_able_to(:"index_event/courses", token.layer)
      end

      it "may not show if disabled" do
        token.update(events: false)
        event = Fabricate(:event, groups: [groups(:top_group)])
        is_expected.not_to be_able_to(:show, event)
      end
    end
  end

  describe :event_kinds do
    let(:token) { service_tokens(:rejected_top_layer_token) }

    it "may read event kind when token has event flag" do
      token.update!(events: true)
      is_expected.to be_able_to(:index, Event::Kind)
      is_expected.to be_able_to(:show, Event::Kind.new)
    end

    it "may not read event kind when token does not have event flag" do
      token.update!(events: false)
      is_expected.not_to be_able_to(:index, Event::Kind)
      is_expected.not_to be_able_to(:show, Event::Kind.new)
    end
  end

  describe :groups do
    context "authorized" do
      let(:token) { service_tokens(:permitted_top_layer_token) }

      it "may show layer" do
        is_expected.to be_able_to(:show, token.layer)
      end

      it "may show details of layer" do
        is_expected.to be_able_to(:show_details, token.layer)
      end

      it "may show subgroup" do
        is_expected.to be_able_to(:show, groups(:top_group))
      end

      it "may show details of subgroup" do
        is_expected.to be_able_to(:show_details, groups(:top_group))
      end

      it "may show subgroup from other layer" do
        is_expected.to be_able_to(:show, groups(:bottom_layer_one))
      end

      it "may show details of subgroup from other layer" do
        is_expected.to be_able_to(:show_details, groups(:bottom_layer_one))
      end
    end

    context "unauthorized" do
      let(:token) { service_tokens(:rejected_top_layer_token) }

      it "may not permit any write actions" do
        is_expected.not_to be_able_to(:create, token.layer)
        is_expected.not_to be_able_to(:update, token.layer)
      end

      it "may not show if disabled" do
        is_expected.not_to be_able_to(:show, token.layer)
      end
    end
  end

  describe :invoices do
    context "authorized" do
      let(:token) { service_tokens(:permitted_top_layer_token) }

      it "may index" do
        is_expected.to be_able_to(:index, Invoice)
        is_expected.to be_able_to(:index, InvoiceItem)
      end

      it "may show" do
        is_expected.to be_able_to(:show, token.layer.issued_invoices.build)
        is_expected.to be_able_to(:show, token.layer.issued_invoices.build.invoice_items.build)
      end

      it "may show independently if group access" do
        token.update!(groups: false)
        is_expected.to be_able_to(:show, token.layer.issued_invoices.build)
        is_expected.to be_able_to(:show, token.layer.issued_invoices.build.invoice_items.build)
      end

      it "may not show invoice of sub layer" do
        is_expected.not_to be_able_to(:show, groups(:bottom_layer_one).issued_invoices.build)
      end
    end

    context "unauthorized" do
      let(:token) { service_tokens(:rejected_top_layer_token) }

      it "may not show" do
        is_expected.not_to be_able_to(:show, token.layer.issued_invoices.build)
      end

      it "may not index_issued_invoices" do
        is_expected.not_to be_able_to(:index_issued_invoices, token.layer)
      end

      it "may not index_issued_invoices of sub layer" do
        is_expected.not_to be_able_to(:index_issued_invoices, groups(:bottom_layer_one))
      end
    end
  end

  describe :event do
    context "authorized" do
      let(:token) { service_tokens(:permitted_top_layer_token) }

      it "may list_available" do
        is_expected.to be_able_to(:list_available, Event)
      end
    end

    context "unauthorized" do
      let(:token) { service_tokens(:rejected_top_layer_token) }

      it "may list_available" do
        is_expected.not_to be_able_to(:list_available, Event)
      end
    end
  end

  describe :event_participations do
    let(:event_participation) { event_participations(:top) }

    context "authorized" do
      let(:token) { service_tokens(:permitted_top_layer_token) }

      it "may index" do
        is_expected.to be_able_to(:index, Event::Participation)
      end

      it "may show" do
        is_expected.to be_able_to(:show, event_participation)
      end
    end

    context "unauthorized" do
      let(:token) { service_tokens(:rejected_top_layer_token) }

      it "may not index" do
        is_expected.not_to be_able_to(:index, Event::Participation)
      end

      it "may not show" do
        is_expected.not_to be_able_to(:show, event_participation)
      end
    end
  end

  describe :mailing_lists do
    let(:mailing_list) { mailing_lists(:leaders) }

    ServiceToken::PERMISSIONS.each do |permission|
      context "authorized with #{permission}" do
        let(:token) { service_tokens(:permitted_top_layer_token) }

        before { token.update!(permission: permission) }

        it "may show" do
          is_expected.to be_able_to(:show, mailing_list)
        end

        it "may show for list in same layer" do
          list = groups(:top_group).mailing_lists.create!(name: "list")
          is_expected.to be_able_to(:show, list)
        end

        it "may not show for list in sub layer" do
          list = groups(:bottom_layer_one).mailing_lists.create!(name: "list")
          is_expected.not_to be_able_to(:show, list)
        end
      end
    end

    context "unauthorized" do
      let(:token) { service_tokens(:rejected_top_layer_token) }

      it "may not show" do
        is_expected.not_to be_able_to(:show, mailing_list)
      end
    end
  end

  describe :roles do
    let(:role) { roles(:top_leader) }
    let(:token) { service_tokens(:permitted_top_layer_token) }

    context "authorized" do
      it "may index" do
        is_expected.to be_able_to(:index, Role)
      end

      it "may create" do
        is_expected.to be_able_to(:create, Role.new(group: groups(:top_group), person: people(:top_leader)))
      end

      it "may update" do
        is_expected.to be_able_to(:update, role)
      end

      it "may destroy" do
        is_expected.to be_able_to(:destroy, role)
      end
    end

    context "unauthorized" do
      before { token.people = false }

      it "may not index" do
        is_expected.not_to be_able_to(:index, Role)
      end

      it "may not create" do
        is_expected.not_to be_able_to(:create, Role.new(group: groups(:top_group), person: people(:top_leader)))
      end

      it "may not update" do
        is_expected.not_to be_able_to(:update, role)
      end

      it "may not destroy" do
        is_expected.not_to be_able_to(:destroy, role)
      end
    end
  end

  describe :register_people do
    let(:token) { service_tokens(:permitted_top_layer_token) }
    let(:top_group) { groups(:top_layer) }
    let(:top_subgroup) { groups(:top_group) }
    let(:bottom_group) { groups(:bottom_layer_one) }

    before do
      allow_any_instance_of(GroupDecorator).to receive(:allowed_roles_for_self_registration)
        .and_return([Group::BottomGroup::NoPermissions])
      top_group.update!(self_registration_role_type: "Group::BottomGroup::NoPermissions")
      top_subgroup.update!(self_registration_role_type: "Group::BottomGroup::NoPermissions")
      bottom_group.update!(self_registration_role_type: "Group::BottomGroup::NoPermissions")
    end

    context "authorized with layer_and_below_full" do
      before do
        token.update(register_people: true, permission: :layer_and_below_full)
      end

      it "may register people in token layer" do
        is_expected.to be_able_to(:register_people, top_group)
      end

      it "may register people in same layer" do
        is_expected.to be_able_to(:register_people, top_subgroup)
      end

      it "may not register people in token layer if self registration not active" do
        top_group.update(self_registration_role_type: nil)
        is_expected.not_to be_able_to(:register_people, top_group)
      end

      it "may not register people in same layer if self registration not active" do
        top_subgroup.update(self_registration_role_type: nil)
        is_expected.not_to be_able_to(:register_people, top_subgroup)
      end

      it "may register people in layer below" do
        is_expected.to be_able_to(:register_people, bottom_group)
      end

      it "may not register people in layer above" do
        token.update(layer_group_id: bottom_group.id)
        is_expected.not_to be_able_to(:register_people, top_group)
      end
    end

    context "authorized with layer_full" do
      before { token.update(register_people: true, permission: :layer_full) }

      it "may register people in token layer" do
        is_expected.to be_able_to(:register_people, top_group)
      end

      it "may register people in same layer" do
        is_expected.to be_able_to(:register_people, top_subgroup)
      end

      it "may not register people in token layer if self registration not active" do
        top_group.update(self_registration_role_type: nil)
        is_expected.not_to be_able_to(:register_people, top_group)
      end

      it "may not register people in same layer if self registration not active" do
        top_subgroup.update(self_registration_role_type: nil)
        is_expected.not_to be_able_to(:register_people, top_subgroup)
      end

      it "may not register people in layer below" do
        is_expected.not_to be_able_to(:register_people, bottom_group)
      end

      it "may not register people in layer above" do
        token.update(layer_group_id: bottom_group.id)
        is_expected.not_to be_able_to(:register_people, top_group)
      end
    end

    context "without register_people permission" do
      before { token.update(register_people: false, permission: :layer_and_below_full) }

      it "may not register people in token layer" do
        is_expected.not_to be_able_to(:register_people, top_group)
      end

      it "may not register people in same layer" do
        is_expected.not_to be_able_to(:register_people, top_subgroup)
      end

      it "may not register people in layer below" do
        is_expected.not_to be_able_to(:register_people, bottom_group)
      end

      it "may not register people in layer above" do
        token.update(layer_group_id: bottom_group.id)
        is_expected.not_to be_able_to(:register_people, top_group)
      end
    end

    context "without _full permission" do
      before { token.update(register_people: true, permission: :layer_and_below_read) }

      it "may not register people in token layer" do
        is_expected.not_to be_able_to(:register_people, top_group)
      end

      it "may not register people in same layer" do
        is_expected.not_to be_able_to(:register_people, top_subgroup)
      end

      it "may not register people in layer below" do
        is_expected.not_to be_able_to(:register_people, bottom_group)
      end

      it "may not register people in layer above" do
        token.update(layer_group_id: bottom_group.id)
        is_expected.not_to be_able_to(:register_people, top_group)
      end
    end
  end

  describe :people_managers do
    let(:managed) { people(:top_leader) }
    let(:people_manager) { PeopleManager.new(managed: managed, manager: Fabricate(:person)) }

    context "with write permission and people scope" do
      let(:token) { service_tokens(:permitted_top_layer_token) }

      it "may create and destroy the relation" do
        is_expected.to be_able_to(:create_manager, people_manager)
        is_expected.to be_able_to(:create_managed, people_manager)
        is_expected.to be_able_to(:destroy_manager, people_manager)
        is_expected.to be_able_to(:destroy_managed, people_manager)
      end
    end

    context "without write permission" do
      let(:token) do
        service_tokens(:permitted_top_layer_token).tap { |t| t.update!(permission: :layer_and_below_read) }
      end

      it "may not create nor destroy the relation" do
        is_expected.not_to be_able_to(:create_manager, people_manager)
        is_expected.not_to be_able_to(:destroy_manager, people_manager)
      end
    end

    context "without people scope" do
      let(:token) { service_tokens(:permitted_top_layer_token).tap { |t| t.update!(people: false) } }

      it "may not create nor destroy the relation" do
        is_expected.not_to be_able_to(:create_manager, people_manager)
        is_expected.not_to be_able_to(:destroy_manager, people_manager)
      end
    end
  end

  describe :qualifications do
    let(:token) { Fabricate(:service_token, layer: groups(:top_layer)) }

    it "may not index without qualifications flag" do
      is_expected.not_to be_able_to(:index, Qualification)
    end

    it "may index if qualifications flag is set" do
      token.update(qualifications: true)
      is_expected.to be_able_to(:index, Qualification)
    end
  end

  describe :register_participations do
    let(:token) { service_tokens(:permitted_top_layer_token) }
    let(:top_event) { events(:top_event) }
    let(:bottom_event) { Fabricate(:event, groups: [groups(:bottom_layer_one)]) }

    before do
      allow(FeatureGate).to receive(:enabled?).and_call_original
      allow(FeatureGate).to receive(:enabled?).with("event.api_registrations").and_return(true)
    end

    context "authorized with layer_and_below_full" do
      before { token.update!(register_event_participations: true, permission: :layer_and_below_full) }

      it "may register participations for events in token layer" do
        is_expected.to be_able_to(:register_participations, top_event)
      end

      it "may register participations for events in layer below" do
        is_expected.to be_able_to(:register_participations, bottom_event)
      end

      it "may not register participations for events in layer above" do
        token.update!(layer_group_id: groups(:bottom_layer_one).id)
        is_expected.not_to be_able_to(:register_participations, top_event)
      end
    end

    context "authorized with layer_full" do
      before { token.update!(register_event_participations: true, permission: :layer_full) }

      it "may register participations for events in token layer" do
        is_expected.to be_able_to(:register_participations, top_event)
      end

      it "may not register participations for events in layer below" do
        is_expected.not_to be_able_to(:register_participations, bottom_event)
      end
    end

    it "may not register participations without register_event_participations scope" do
      token.update!(register_event_participations: false, permission: :layer_and_below_full)
      is_expected.not_to be_able_to(:register_participations, top_event)
    end

    it "may not register participations without _full permission" do
      token.update!(register_event_participations: true, permission: :layer_and_below_read)
      is_expected.not_to be_able_to(:register_participations, top_event)
    end

    it "may not register participations if the feature is disabled" do
      allow(FeatureGate).to receive(:enabled?).with("event.api_registrations").and_return(false)
      token.update!(register_event_participations: true, permission: :layer_and_below_full)
      is_expected.not_to be_able_to(:register_participations, top_event)
    end
  end
end
