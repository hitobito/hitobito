# frozen_string_literal: true

#  Copyright (c) 2020-2026, Pfadibewegung Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe LayoutHelper do
  include UploadDisplayHelper

  describe "#sign_out_path" do
    let(:person) { Fabricate(:person) }

    before do
      session[:origin_user] = people(:top_leader).id
      allow(helper).to receive(:current_user).and_return(person)
    end

    it "stops impersonation of a person without roles via root group" do
      expect(helper.sign_out_path).to eq group_person_impersonate_path(groups(:top_layer), person)
    end
  end

  describe "#meta_tags_from_settings" do
    it "renders nothing when meta tags are not configured" do
      allow(Settings.application).to receive(:meta_tags).and_return(nil)
      expect(helper.meta_tags_from_settings).to be_blank
    end

    it "renders nothing when meta tags are empty" do
      allow(Settings.application).to receive(:meta_tags).and_return([])
      expect(helper.meta_tags_from_settings).to be_blank
    end

    it "renders meta tags with arbitrary keys" do
      allow(Settings.application).to receive(:meta_tags).and_return([
        {name: "description",
         content: "My site"},
        {"http-equiv" => "refresh",
         :content => "30"},
        {property: "og:site_name",
         content: "hitobito"}
      ])

      node = Capybara::Node::Simple.new(helper.meta_tags_from_settings)
      expect(node).to have_css('meta[name="description"][content="My site"]', visible: :hidden)
      expect(node).to have_css('meta[http-equiv="refresh"][content="30"]', visible: :hidden)
      expect(node).to have_css('meta[property="og:site_name"][content="hitobito"]', visible: :hidden)
    end

    it "skips blank meta tag entries" do
      allow(Settings.application).to receive(:meta_tags).and_return([{}, nil])
      expect(helper.meta_tags_from_settings).to be_blank
    end
  end

  describe "#header_logo" do
    context "with group" do
      let(:group) { groups(:bottom_group_one_one_one) }
      let(:parent) { groups(:bottom_group_one_one) }
      let(:grandparent) { groups(:bottom_layer_one) }
      let(:app_logo) { "/assets/logo-[0-9a-f]+\\.png" }

      before { assign(:group, group) }

      it "should find the logo directly on the visible group" do
        group.logo.attach(
          io: File.open("spec/fixtures/person/test_picture.jpg"),
          filename: "test_picture.jpeg"
        )

        expect(helper.header_logo).to eql(image_tag(upload_url(group, :logo)))
      end

      it "should find the logo on a parent group" do
        parent.logo.attach(
          io: File.open("spec/fixtures/person/test_picture2.jpg"),
          filename: "test_picture2.jpg"
        )

        expect(helper.header_logo).to eql(image_tag(upload_url(parent, :logo)))
      end

      it "should return the correct logo, when multiple are available." do
        grandparent.logo.attach(
          io: File.open("spec/fixtures/person/test_picture2.jpg"),
          filename: "test_picture2.jpg"
        )
        parent.logo.attach(
          io: File.open("spec/fixtures/person/test_picture.jpg"),
          filename: "test_picture.jpg"
        )

        expect(helper.header_logo).to eql(image_tag(upload_url(parent, :logo)))
      end

      it "should return nil when not viewing a group" do
        assign(:group, nil)

        expect(helper.header_logo).to match Regexp.new("<img alt=\"hitobito\" src=\"#{app_logo}\" />")
      end

      it "should return nil when no logo is set" do
        expect(helper.header_logo).to match Regexp.new("<img alt=\"hitobito\" src=\"#{app_logo}\" />")
      end
    end

    context "with multilanguage logo" do
      before do
        @initial_logo = Settings.application.logo.dup

        Settings.application.logo.multilanguage_image = {
          de: "de_logo.png",
          fr: "fr_logo.png",
          it: "it_logo.png"
        }
      end

      after { Settings.application.logo = @initial_logo }

      it "should return the logo for multilanguage image" do
        [:fr, :it, :de].each do |locale|
          I18n.with_locale(locale) do
            logo = "#{locale}_logo.png"
            allow(helper).to receive(:wagon_image_tag).with(logo,
              alt: Settings.application.name).and_return logo

            expect(helper.header_logo).to eql(logo)
          end
        end

        I18n.with_locale(:en) do
          logo = "logo.png"
          allow(helper).to receive(:wagon_image_tag).with(logo,
            alt: Settings.application.name).and_return logo

          expect(helper.header_logo).to eql(logo)
        end
      end
    end

    context "without multilanguage logo" do
      let(:logo) { "logo.png" }

      it "should return the same logo" do
        [:fr, :it, :de].each do |locale|
          I18n.with_locale(locale) do
            allow(helper).to receive(:wagon_image_tag).with(logo,
              alt: Settings.application.name).and_return logo

            expect(helper.header_logo).to eql(logo)
          end
        end
      end
    end
  end

  context "#icon" do
    it "emits an html-tag with the icon css-class" do
      expect(helper.icon(:edit)).to eq('<i class="fas fa-edit"></i>')
    end

    it "dasherizes the css-class" do
      expect(extract_classes(helper.icon(:hand_point_up))).to include("fa-hand-point-up")
    end

    it "uses the filled-form by default" do
      expect(extract_classes(helper.icon(:edit))).to include("fas")
    end

    it "can add the non-filled form" do
      expect(extract_classes(helper.icon(:edit, filled: false))).to include("far")
    end

    # sorry for this violation of demeter
    def extract_classes(tag_string)
      Nokogiri::HTML.fragment(tag_string) # NodeSet
        .children # Array
        .first # Element
        .attributes["class"] # Attr
        .value # String
        .split(" ")
    end
  end

  describe "#badge" do
    def build_node(text)
      Capybara::Node::Simple.new(text)
    end

    it "renders badge with text" do
      node = build_node(badge("label"))
      expect(node).to have_css "span.badge.bg-default", text: "label"
    end

    it "second argument styles badge" do
      node = build_node(badge("label", "secondary"))
      expect(node).to have_css "span.badge.bg-secondary"
    end

    it "third argument sets a tooltip and bootstrap toggle" do
      node = build_node(badge("label", nil, "the title"))
      expect(node).to have_css "span[data-bs-toggle=tooltip]"
      expect(node).to have_css "span[title='the title']"
    end

    it "sets bs-html when passing html content" do
      node = build_node(badge("label", nil, "the <i>title</i>"))
      expect(node).to have_css "span[data-bs-toggle=tooltip]"
      expect(node).to have_css "span[data-bs-html=true]"
      expect(node).to have_css "span[title='the <i>title</i>']"
    end
  end

  describe "#turbo_track" do
    it "tracks the bundles in production" do
      allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))

      expect(helper.turbo_track).to eq "reload"
    end

    it "does not track them elsewhere, so livereload can swap the stylesheet" do
      allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("development"))

      expect(helper.turbo_track).to be_nil
    end
  end

  describe "#logo_custom_properties_tag" do
    def properties
      helper.logo_custom_properties_tag.scan(/--([\w-]+): ([^;]+);/).to_h
    end

    it "renders the configured logo dimensions" do
      allow(Settings.application.logo).to receive_messages(width: 230, height: 40,
        background_color: "none")

      expect(properties).to include("logo-width" => "230px", "logo-height" => "40px")
    end

    it "is a no-op box without a background color" do
      allow(Settings.application.logo).to receive(:background_color).and_return("none")

      expect(properties).to include("logo-background-color" => "transparent",
        "logo-padding" => "0.5rem")
    end

    it "boxes the logo when a background color is configured" do
      allow(Settings.application.logo).to receive(:background_color).and_return("#ffffff")

      expect(properties).to include("logo-background-color" => "#ffffff",
        "logo-padding" => "10px")
    end
  end
end
