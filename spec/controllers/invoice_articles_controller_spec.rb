#  Copyright (c) 2017-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe InvoiceArticlesController do
  let(:group) { groups(:bottom_layer_one) }
  let(:person) { people(:bottom_member) }

  before { sign_in(person) }

  context "authorization" do
    it "may index when person has finance permission on layer group" do
      get :index, params: {group_id: group.id}
      expect(response).to be_successful
    end

    it "may edit when person has finance permission on layer group" do
      invoice = InvoiceArticle.create!(group: group, number: 1, name: "test")
      get :edit, params: {group_id: group.id, id: invoice.id}
      expect(response).to be_successful
    end

    it "may not index when person has no finance permission on layer group" do
      expect do
        get :index, params: {group_id: groups(:top_layer).id}
      end.to raise_error(CanCan::AccessDenied)
    end

    it "may not edit when person has no finance permission on layer group" do
      invoice = InvoiceArticle.create!(group: groups(:top_layer), number: 1, name: "test")
      expect do
        get :edit, params: {group_id: groups(:top_layer).id, id: invoice.id}
      end.to raise_error(CanCan::AccessDenied)
    end
  end

  it "GET#index sorts by translated name" do
    get :index, params: {group_id: group.id, sort: :name, sort_dir: :desc}

    expect(assigns(:invoice_articles).map(&:name))
      .to eq ["Beitrag Kinder", "Beitrag Erwachsene", "Abonnement der Mitgliederzeitschrift"]
  end

  it "GET#show renders texts of all languages as json" do
    article = invoice_articles(:beitrag)
    article.update!(name_fr: "Cotisation adultes", description_fr: "Cotisation normale")

    get :show, params: {group_id: group.id, id: article.id}, format: :json

    expect(response.parsed_body).to include(
      "name" => "Beitrag Erwachsene", "name_fr" => "Cotisation adultes",
      "description_fr" => "Cotisation normale"
    )
  end

  it "POST#create stores translated name" do
    post :create, params: {group_id: group.id,
                           invoice_article: {number: "1", name: "Stift", name_fr: "Crayon"}}

    expect(InvoiceArticle.find_by(number: "1").name_fr).to eq "Crayon"
  end

  context "sheets" do
    render_views

    let(:dom) { Capybara::Node::Simple.new(response.body) }

    it "GET#edit nests the article below the article list" do
      article = invoice_articles(:beitrag)

      get :edit, params: {group_id: group.id, id: article.id}

      expect(dom).to have_link "Rechnungsartikel",
        href: group_invoice_articles_path(group, returning: true)
      expect(dom).to have_css "h1", text: "BEI-18 - Beitrag Erwachsene"
    end

    it "GET#index shows the article list below the group" do
      get :index, params: {group_id: group.id}

      expect(dom).not_to have_link "Rechnungsartikel",
        href: group_invoice_articles_path(group, returning: true)
      expect(dom).to have_css "h1", text: "Rechnungsartikel"
    end
  end

  it "routes show only as json" do
    path = "/groups/#{group.id}/invoice_articles/#{invoice_articles(:beitrag).id}"

    expect(Rails.application.routes.recognize_path("#{path}.json")).to include(action: "show")
    expect { Rails.application.routes.recognize_path(path) }
      .to raise_error(ActionController::RoutingError)
  end

  it "PATCH#update redirects to index page" do
    article = invoice_articles(:beitrag)

    patch :update, params: {group_id: group.id, id: article.id, invoice_article: {name: "Neu"}}

    expect(response).to redirect_to(group_invoice_articles_path(group, returning: true))
  end

  it "POST#create redirects to index page" do
    post :create, params: {group_id: group.id, invoice_article: {number: "1", name: "a"}}
    expect(response).to redirect_to(group_invoice_articles_path(group, returning: true))
  end

  context "with prices including vat" do
    render_views

    let(:article) { invoice_articles(:beitrag) }
    let(:dom) { Capybara::Node::Simple.new(response.body) }

    before { group.invoice_config.update_columns(prices_include_vat: true) }

    it "GET#show renders net and gross unit cost as json" do
      get :show, params: {group_id: group.id, id: article.id}, format: :json

      expect(response.parsed_body)
        .to include("unit_cost" => "10.0", "unit_cost_gross" => "10.8", "vat_rate" => "8.0")
    end

    it "GET#index shows unit cost including vat" do
      get :index, params: {group_id: group.id}

      expect(dom).to have_css "th", text: "Preis inkl. MWSt."
      expect(dom).to have_css "td", text: "CHF 10.80"
    end

    it "GET#edit shows unit cost including vat" do
      get :edit, params: {group_id: group.id, id: article.id}

      expect(dom).to have_field "Preis inkl. MWSt.", with: "10.80"
    end

    it "PATCH#update stores gross unit cost and derives net unit cost" do
      patch :update, params: {group_id: group.id, id: article.id,
                              invoice_article: {unit_cost_gross: "21.62", vat_rate: "8.1"}}

      expect(article.reload.unit_cost).to eq 20.0
      expect(article.unit_cost_gross).to eq BigDecimal("21.62")
    end

    it "GET#edit without prices including vat clears the gross unit cost" do
      article.update!(unit_cost_gross: 21.62, vat_rate: 8.1)
      group.invoice_config.update_columns(prices_include_vat: false)

      get :edit, params: {group_id: group.id, id: article.id}

      expect(dom).to have_css "input[name='invoice_article[unit_cost]']"
      expect(dom).to have_css "input[type=hidden][name='invoice_article[unit_cost_gross]'][value='']",
        visible: false
    end
  end
end
