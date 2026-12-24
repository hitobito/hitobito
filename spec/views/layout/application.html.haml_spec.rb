# frozen_string_literal: true

#  Copyright (c) 2026, Die Mitte. This file is part of
#  hitobito_die_mitte and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"
describe "layouts/application.html.haml" do
  subject { Capybara::Node::Simple.new(raw(rendered)) }

  before do
    allow(controller).to receive(:current_person).and_return(person)
    allow(controller).to receive(:current_user).and_return(person)
    allow(controller).to receive(:origin_user).and_return(person)
    allow(view).to receive(:person_signed_in?).and_return(true)
    allow(view).to receive(:current_person).and_return(person)
    allow(view).to receive(:current_user).and_return(person)
    allow(view).to receive(:origin_user).and_return(person)
    allow(view).to receive(:person_home_path).and_return("")
    allow(view).to receive(:url_for).and_return("")
  end

  context "nav-left" do
    let(:person) { people(:top_leader) }

    context "with roles" do
      it "shows nav-left" do
        render
        expect(subject).to have_css("nav.nav-left")
      end

      it "shows nav-left menu toggle button" do
        render
        expect(subject).to have_css("a.toggle-nav.visible-phone.d-md-none", text: "Menü")
      end

      it "shows logout button in nav menu" do
        render
        within("nav.nav-left") do
          expect(subject).to have_css("a.d-none.d-md-block", text: "Abmelden")
        end
      end

      # check for bootstrap md screensize class
      it "does not show general logout button on smaller screens" do
        render
        expect(subject).to have_css("a.d-md-block", text: "Abmelden")
      end
    end

    context "root user" do
      before do
        person.roles.destroy_all
        allow(person).to receive(:root?).and_return(true)
        render
      end

      it "shows nav-left" do
        expect(subject).to have_css("nav.nav-left")
      end

      it "shows nav-left menu toggle button" do
        expect(subject).to have_css("a.toggle-nav.visible-phone.d-md-none", text: "Menü")
      end

      it "shows logout button in nav menu" do
        within("nav.nav-left") do
          expect(subject).to have_css("a.d-none.d-md-block", text: "Abmelden")
        end
      end

      # check for bootstrap md screensize class
      it "does not show general logout button on smaller screens" do
        expect(subject).to have_css("a.d-md-block", text: "Abmelden")
      end
    end

    context "with basic_permission_only" do
      before do
        allow(person).to receive(:basic_permissions_only?).and_return(true)
        render
      end

      it "does not show nav-left" do
        expect(subject).not_to have_css("nav.nav-left")
      end

      it "does not show nav-left menu toggle button" do
        expect(subject).not_to have_css("a.toggle-nav.visible-phone.d-md-none", text: "Menü")
      end

      it "does not show logout button in nav menu" do
        within("nav.nav-left") do
          expect(subject).not_to have_css("a.d-none.d-md-block", text: "Abmelden")
        end
      end

      it "shows general logout button on smaller screens" do
        expect(subject).to have_css("a:not(.d-md-block)", text: "Abmelden")
      end
    end

    context "without roles" do
      before do
        person.roles.destroy_all
        render
      end

      it "does not show nav-left" do
        expect(subject).not_to have_css("nav.nav-left")
      end

      it "does not show nav-left menu toggle button" do
        expect(subject).not_to have_css("a.toggle-nav.visible-phone.d-md-none", text: "Menü")
      end

      it "does not show logout button in nav menu" do
        within("nav.nav-left") do
          expect(subject).not_to have_css("a.d-none.d-md-block", text: "Abmelden")
        end
      end

      it "shows general logout button on smaller screens" do
        expect(subject).to have_css("a:not(.d-md-block)", text: "Abmelden")
      end
    end

    it "shows job observation icon" do
      render
      expect(subject).to have_css("#page-header #job-observations-link-with-badge")
    end

    it "does not show job observations icon without index permission" do
      allow(view).to receive(:can?).and_call_original
      allow(view).to receive(:can?).with(:index, JobObservation).and_return(false)

      render
      expect(subject).to have_no_css("#page-header #job-observations-link-with-badge")
    end
  end

  context "meta tags from settings" do
    let(:person) { people(:top_leader) }

    it "renders multiple configured meta tags" do
      allow(Settings.application).to receive(:meta_tags).and_return([
        {name: "test meta tag", content: "hello world"},
        {"http-equiv" => "foo", :content => "bar"}
      ])
      render
      expect(subject).to have_css('meta[name="test meta tag"][content="hello world"]', visible: :hidden)
      expect(subject).to have_css('meta[http-equiv="foo"][content="bar"]', visible: :hidden)
    end

    it "renders without configured meta tags" do
      allow(Settings.application).to receive(:meta_tags).and_return(nil)
      expect { render }.not_to raise_error
      expect(subject).to have_css("title", visible: :hidden)
    end
  end

  context "impersonation banner" do
    let(:person) { people(:top_leader) }

    context "when a stale origin_user session lingers without a signed-in user" do
      before do
        session[:origin_user] = person.id
        allow(controller).to receive(:current_person).and_return(nil)
        allow(controller).to receive(:current_user).and_return(nil)
        allow(view).to receive(:person_signed_in?).and_return(false)
        allow(view).to receive(:current_person).and_return(nil)
        allow(view).to receive(:current_user).and_return(nil)
      end

      it "does not raise and does not render the impersonation banner" do
        expect { render }.not_to raise_error
        expect(subject).not_to have_css(".user-impersonation")
      end
    end
  end
end
