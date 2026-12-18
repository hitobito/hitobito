#  Copyright (c) 2012-2026, Schweizer Blasmusikverband. This file is part of
#  hitobito_sbv and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe TagListsController do
  before { sign_in(people(:top_leader)) }

  let(:group) { groups(:top_group) }
  let(:leader) { people(:top_leader) }
  let(:bottom_member) { people(:bottom_member) }
  let(:root) { people(:root) }

  let(:tag_list_double) { double("tag_list") }
  let(:people_list_double) { double("people_list") }

  def deny_create_tags(people = anything)
    allow(controller).to receive(:can?).and_call_original
    allow(controller).to receive(:can?).with(:create_tags, people).and_return(false)
  end

  context "authorization" do
    it "filters out people whose tags we cannot manage from create request" do
      post :create, params: {
        group_id: group.id,
        ids: [root.id, bottom_member.id].join(","),
        tags: "Tagname"
      }

      expect(assigns(:people)).to contain_exactly bottom_member
    end

    it "leaves people whose tags we can manage from create request" do
      post :create, params: {
        group_id: group.id,
        ids: [leader.id, bottom_member.id].join(","),
        tags: "Tagname"
      }

      expect(assigns(:people)).to contain_exactly leader, bottom_member
    end

    it "filters out people whose tags we cannot manage from destroy request" do
      post :destroy, params: {
        group_id: group.id,
        ids: [root.id, bottom_member.id].join(","),
        tags: "Tagname"
      }

      expect(assigns(:people)).to contain_exactly bottom_member
    end
  end

  context "GET modal for bulk creating tags" do
    it "shows modal for select people" do
      person_query_double = double("person_query")
      allow(Person).to receive(:from).and_return(person_query_double)
      allow(person_query_double).to receive(:count).and_return(2)

      get :new, xhr: true, params: {
        group_id: group.id,
        ids: [leader.id, bottom_member.id].join(",")
      }, format: :js

      expect(response).to have_http_status(:ok)
      expect(response).to render_template("tag_lists/new")

      expect(assigns(:people))
        .to contain_exactly(leader, bottom_member)
        .and have(person_query_double.count).items
    end

    it "shows modal for all people" do
      role_type_ids = [leader, bottom_member].map do |p|
        p.roles.map { |r| r.class.type_id }
      end.flatten.uniq

      get :new, xhr: true,
        params: {
          group_id: groups(:top_layer).id,
          ids: "all",
          filters: {role: {kind: "active_today", role_type_ids: role_type_ids}},
          range: "deep"
        }, format: :js

      expect(response).to have_http_status(:ok)
      expect(response).to render_template("tag_lists/new")
      expect(assigns(:people)).to contain_exactly leader, bottom_member
    end
  end

  context "POST create" do
    it "creates a tag and displays flash message" do
      expect_any_instance_of(Bulk::TagAddJob).to receive(:enqueue!)

      post :create, params: {group_id: group.id, ids: [bottom_member.id].join(","), tags: "new tag"}
      expect(flash[:notice]).to include "Ein Tag wurde erstellt"
    end

    it "creates zero tags and displays flash message" do
      expect_any_instance_of(Bulk::TagAddJob).to receive(:enqueue!)

      post :create, params: {group_id: group.id, ids: "", tags: "new tag"}
      expect(flash[:notice]).to include "Es wurden keine Tags erstellt"
    end

    it "creates many tags and displays flash message" do
      people_ids = (1..17).to_a.map do
        Fabricate(
          Group::BottomLayer::Member.sti_name.to_sym,
          group: groups(:bottom_layer_one)
        ).person_id
      end

      expect_any_instance_of(Bulk::TagAddJob).to receive(:enqueue!)

      post :create, params: {group_id: group.id, ids: people_ids.join(","), tags: "new tag"}
      expect(flash[:notice]).to include "Tags auf 17 Personen werden im Hintergrund erstellt"
    end

    it "creates many tags on 'all' and displays flash message" do
      role_type_ids = [leader, bottom_member].map do |p|
        p.roles.map { |r| r.class.type_id }
      end.flatten.uniq

      post :create, params: {
        group_id: groups(:top_layer).id,
        ids: "all",
        filters: {role: {kind: "active_today", role_type_ids: role_type_ids}},
        range: "deep",
        tags: "new tag"
      }
      expect(flash[:notice]).to include "Tags auf 2 Personen werden im Hintergrund erstellt"
    end

    context "without create_tags permission" do
      before do
        Fabricate(:tag, name: "Existing")
        deny_create_tags
      end

      def add_tags(tags, **params)
        post :create, params: {group_id: group.id, ids: bottom_member.id, tags: tags, **params}
      end

      it "rejects unknown tags" do
        expect { add_tags("existing, foo, lang: de", range: "deep") }
          .not_to change { [Delayed::Job.count, ActsAsTaggableOn::Tag.count] }

        expect(flash[:notice]).to be_nil
        expect(flash[:alert]).to eq "Es wurden keine Tags hinzugefügt. Folgende Tags existieren nicht " \
          "und du darfst keine neuen Tags erstellen: foo, lang:de"
        expect(response).to redirect_to(group_people_path(group, range: "deep"))
      end

      it "adds existing tags regardless of case" do
        expect do
          add_tags("existing")
          Delayed::Worker.new.work_off
        end.not_to change { ActsAsTaggableOn::Tag.named("existing").count }.from(1)

        expect(flash[:alert]).to be_nil
        expect(bottom_member.reload.tag_list).to eq ["Existing"]
      end
    end

    it "permits unknown tags if they may be created on one of the people" do
      deny_create_tags(leader)

      expect do
        post :create, params: {group_id: group.id, ids: "#{leader.id},#{bottom_member.id}", tags: "foo"}
      end.to change { Delayed::Job.count }.by(1)
      expect(flash[:alert]).to be_nil
    end
  end

  context "GET modal for bulk deleting tags" do
    it "shows modal" do
      get :deletable, xhr: true, params: {
                                   group_id: group.id,
                                   ids: [leader.id, bottom_member.id].join(",")
                                 },
        format: :js
      expect(response).to have_http_status(:ok)
      expect(response).to render_template("tag_lists/deletable")
      expect(assigns(:people)).to contain_exactly leader, bottom_member
      expect(assigns(:existing_tags)).to be_empty
    end

    it "shows modal with tags and correct count" do
      sign_in(root)
      tag_test = ActsAsTaggableOn::Tag.find_or_create_with_like_by_name("test")
      tag_once = ActsAsTaggableOn::Tag.find_or_create_with_like_by_name("once")
      tag_twice = ActsAsTaggableOn::Tag.find_or_create_with_like_by_name("twice")
      leader.tag_list.add(tag_test, tag_once, tag_twice)
      leader.save!
      root.tag_list.add(tag_twice)
      root.save!
      bottom_member.tag_list.add(tag_once, "another")
      bottom_member.save!
      get :deletable, xhr: true, params: {group_id: group.id, ids: [leader.id, root.id].join(",")},
        format: :js
      expect(response).to have_http_status(:ok)
      expect(response).to render_template("tag_lists/deletable")
      expect(assigns(:people)).to contain_exactly leader, root
      expect(assigns(:existing_tags)).to eq({
        tag_test => 1,
        tag_once => 1,
        tag_twice => 2
      })
    end
  end

  context "DELETE destroy" do
    it "removes a tag and displays flash message" do
      expect_any_instance_of(Bulk::TagRemoveJob).to receive(:enqueue!)

      post :destroy, params: {group_id: group.id, ids: [leader.id].join(","), tags: "existing"}
      expect(flash[:notice]).to include "Ein Tag wurde entfernt"
    end

    it "removes zero tags and displays flash message" do
      expect_any_instance_of(Bulk::TagRemoveJob).to receive(:enqueue!)

      post :destroy, params: {group_id: group.id, ids: "", tags: "existing"}
      expect(flash[:notice]).to include "Es wurden keine Tags entfernt"
    end

    it "removes many tags and displays flash message" do
      people_ids = (1..17).to_a.map do
        Fabricate(
          Group::BottomLayer::Member.sti_name.to_sym,
          group: groups(:bottom_layer_one)
        ).person_id
      end

      expect_any_instance_of(Bulk::TagRemoveJob).to receive(:enqueue!)

      post :destroy, params: {group_id: group.id, ids: people_ids.join(","), tags: "existing"}
      expect(flash[:notice]).to include "Tags auf 17 Personen werden im Hintergrund entfernt"
    end
  end

  context "ID list import" do
    let(:group) { groups(:bottom_layer_one) }
    let(:writable) do
      Fabricate.times(2, Group::BottomGroup::Leader.sti_name, group: groups(:bottom_group_one_one))
        .map(&:person)
    end

    before { sign_in(Fabricate(Group::BottomLayer::Leader.sti_name, group: group).person) }

    context "GET new_import" do
      it "renders modal with writable person for tag query" do
        get :new_import, xhr: true, params: {group_id: group.id}, format: :js

        expect(response).to have_http_status(:ok)
        expect(response).to render_template("tag_lists/new_import")
        expect(assigns(:tag_query_person)).to be_present
      end

      it "is denied without import_person_tags permission" do
        sign_in(bottom_member)

        expect do
          get :new_import, xhr: true, params: {group_id: group.id}, format: :js
        end.to raise_error(CanCan::AccessDenied)
      end

      it "is denied if feature is disabled" do
        allow(FeatureGate).to receive(:enabled?).and_call_original
        allow(FeatureGate).to receive(:enabled?).with("people.add_tags_by_person_ids").and_return(false)

        expect do
          get :new_import, xhr: true, params: {group_id: group.id}, format: :js
        end.to raise_error(CanCan::AccessDenied)
      end

      it "is denied on non-layer group" do
        sign_in(leader)

        expect do
          get :new_import, xhr: true, params: {group_id: groups(:top_group).id}, format: :js
        end.to raise_error(CanCan::AccessDenied)
      end
    end

    context "POST import" do
      def import(ids, tags: "CSS_Versand_2026", **params)
        post :import, params: {group_id: group.id, import_ids: ids, tags: tags, **params}
      end

      def enqueued_ids
        job = Delayed::Job.last.payload_object
        job.instance_variable_get(:@ids)
      end

      it "parses ids separated by whitespace, comma or semicolon" do
        ids = [bottom_member.id, *writable.map(&:id)]

        expect do
          import("#{ids[0]}\n  #{ids[1]}; #{ids[2]}\t;,")
        end.to change { Delayed::Job.count }.by(1)

        expect(enqueued_ids).to match_array ids
        expect(flash[:notice]).to eq "Tags auf 3 Personen werden im Hintergrund erstellt"
        expect(flash[:alert]).to be_nil
      end

      it "silently ignores strings instead of ids" do
        import("foo, #{bottom_member.id}; 12abc #{writable.first.id}x -3 4.5 Müller")

        expect(enqueued_ids).to eq [bottom_member.id]
        expect(flash[:notice]).to eq "Tags auf einer Person werden im Hintergrund erstellt"
        expect(flash[:alert]).to be_nil
      end

      it "adds tags to the imported people" do
        import(writable.map(&:id).join(" "), tags: "CSS_Versand_2025, CSS_Versand_2026")
        Delayed::Worker.new.work_off

        writable.each do |person|
          expect(person.reload.tag_list).to match_array %w[CSS_Versand_2025 CSS_Versand_2026]
        end
      end

      it "reports ids not found in or below the group" do
        other_layer = Fabricate(Group::BottomLayer::Member.sti_name,
          group: groups(:bottom_layer_two)).person
        ended = Fabricate(Group::BottomLayer::Member.sti_name, group: group,
          start_on: 1.year.ago, end_on: 1.month.ago).person
        missing = [other_layer.id, ended.id, leader.id, 999999999].sort
        import([bottom_member.id, *missing, -1].shuffle.join(","))

        expect(enqueued_ids).to eq [bottom_member.id]
        expect(flash[:alert]).to eq "Folgende Personennummern wurden nicht gefunden oder du hast keine " \
          "entsprechenden Berechtigungen: #{missing.join(", ")}"
      end

      it "reports ids not writable" do
        invisible = Fabricate(Group::BottomGroup::Member.sti_name,
          group: groups(:bottom_group_one_one)).person
        sign_in(leader)
        post :import, params: {
          group_id: groups(:top_layer).id,
          import_ids: "#{invisible.id} #{bottom_member.id}",
          tags: "CSS_Versand_2026"
        }

        expect(enqueued_ids).to eq [bottom_member.id]
        expect(flash[:alert]).to eq "Folgende Personennummern wurden nicht gefunden oder du hast keine " \
          "entsprechenden Berechtigungen: #{invisible.id}"
      end

      it "limits reported ids to 50" do
        max = Person.maximum(:id)
        import(((max + 1)..(max + 55)).to_a.join(" "))

        listed = ((max + 1)..(max + 50)).to_a.join(", ")
        expect(flash[:alert]).to eq "Folgende Personennummern wurden nicht gefunden oder du hast keine " \
          "entsprechenden Berechtigungen: #{listed} und 5 weitere"
      end

      it "reports single id beyond limit" do
        max = Person.maximum(:id)
        import(((max + 1)..(max + 51)).to_a.join(" "))

        listed = ((max + 1)..(max + 50)).to_a.join(", ")
        expect(flash[:alert]).to eq "Folgende Personennummern wurden nicht gefunden oder du hast keine " \
          "entsprechenden Berechtigungen: #{listed} und eine weitere"
      end

      it "ignores list filter params" do
        filter = PeopleFilter.create!(
          name: "Leaders",
          group: group,
          range: "deep",
          visible: true,
          filter_chain: {role: {role_type_ids: Group::BottomGroup::Leader.type_id.to_s}}
        )

        import("#{bottom_member.id} #{writable.first.id}", ids: "all", filter_id: filter.id)

        expect(enqueued_ids).to contain_exactly(bottom_member.id, writable.first.id)
      end

      it "does not enqueue a job without valid ids" do
        expect { import("foo bar") }.not_to change { Delayed::Job.count }
        expect(flash[:notice]).to eq "Es wurden keine Tags erstellt"
      end

      it "does not enqueue a job without tags" do
        expect { import(bottom_member.id.to_s, tags: "") }.not_to change { Delayed::Job.count }
        expect(flash[:notice]).to eq "Es wurden keine Tags erstellt"
      end

      it "rejects unknown tags without create_tags permission" do
        deny_create_tags

        expect { import(bottom_member.id.to_s) }
          .not_to change { [Delayed::Job.count, ActsAsTaggableOn::Tag.count] }

        expect(flash[:notice]).to be_nil
        expect(flash[:alert]).to eq "Es wurden keine Tags hinzugefügt. Folgende Tags existieren nicht " \
          "und du darfst keine neuen Tags erstellen: CSS_Versand_2026"
        expect(response).to redirect_to(group_people_path(group))
      end

      it "adds existing tags without create_tags permission" do
        Fabricate(:tag, name: "CSS_Versand_2026")
        deny_create_tags

        import(bottom_member.id.to_s)

        expect(enqueued_ids).to eq [bottom_member.id]
        expect(flash[:alert]).to be_nil
      end

      it "is denied without import_person_tags permission" do
        sign_in(bottom_member)

        expect { import(bottom_member.id.to_s) }.to raise_error(CanCan::AccessDenied)
      end
    end
  end
end
