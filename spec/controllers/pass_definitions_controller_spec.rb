#  Copyright (c) 2025-2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe PassDefinitionsController do
  let(:top_leader) { people(:top_leader) }
  let(:root) { people(:root) }
  let(:group) { groups(:top_layer) }

  describe "GET #index" do
    it "lists pass definitions for root" do
      sign_in(root)
      definition = Fabricate(:pass_definition, owner: group)
      get :index, params: {group_id: group.id}
      expect(assigns(:pass_definitions)).to match_array [pass_definitions(:top_layer_pass), definition]
    end

    it "denies index for layer_and_below_full" do
      sign_in(top_leader)
      expect { get :index, params: {group_id: group.id} }
        .to raise_error(CanCan::AccessDenied)
    end

    it "sorts by name" do
      sign_in(root)
      beta = Fabricate(:pass_definition, owner: group, name: "Beta")
      alpha = Fabricate(:pass_definition, owner: group, name: "Alpha")
      get :index, params: {group_id: group.id}
      expect(assigns(:pass_definitions)).to eq [alpha, beta, pass_definitions(:top_layer_pass)]
    end
  end

  describe "POST #create" do
    let(:valid_params) do
      {
        group_id: group.id,
        pass_definition: {
          name: "New Pass",
          description: "A test pass",
          template_key: "default",
          background_color: "#ff0000",
          logo_icon_de: upload("logo-icon.png"),
          logo_banner_de: upload("logo-banner.png"),
          logo_secondary_fr: upload("logo-secondary.png")
        }
      }
    end

    it "creates a new pass definition with logos" do
      sign_in(root)
      expect { post :create, params: valid_params }
        .to change { PassDefinition.count }.by(1)

      definition = PassDefinition.last
      expect(definition.logo_icon_de).to be_attached
      expect(definition.logo_banner_de).to be_attached
      expect(definition.logo_secondary_fr).to be_attached
    end

    it "does not create a pass definition without logos" do
      sign_in(root)
      valid_params[:pass_definition].except!(:logo_icon_de, :logo_banner_de)
      expect { post :create, params: valid_params }
        .not_to change { PassDefinition.count }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "denies creation for layer_and_below_full" do
      sign_in(top_leader)
      expect { post :create, params: valid_params }
        .to raise_error(CanCan::AccessDenied)
    end
  end

  context "with views" do
    render_views

    let(:pass_definition) { Fabricate(:pass_definition, owner: group) }

    before { sign_in(root) }

    it "renders logo upload fields per language" do
      get :new, params: {group_id: group.id}
      expect(response.body).to have_css("input[type=file][name='pass_definition[logo_icon_fr]']")
      expect(response.body).to have_css("input[type=file][name='pass_definition[logo_secondary_it]']")
    end

    it "renders stored logos in form" do
      get :edit, params: {group_id: group.id, id: pass_definition.id}
      expect(response.body).to have_css("img[src*='icon.png']")
    end

    it "submits the background color only from the text field" do
      get :edit, params: {group_id: group.id, id: pass_definition.id}
      expect(response.body).to have_css("input[type=color]:not([name])")
      expect(response.body).to have_css("input[name='pass_definition[background_color]']", count: 1)
    end

    it "renders the add button on index" do
      get :index, params: {group_id: group.id}
      expect(response.body).to have_link("Pass erstellen")
    end

    it "keeps stored logo and checked removal after failed validation" do
      patch :update, params: {group_id: group.id, id: pass_definition.id,
                              pass_definition: {name: "", remove_logo_icon_de: "1"}}
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to have_checked_field("pass_definition[remove_logo_icon_de]")
      expect(response.body).to have_css("img[src*='icon.png']")
    end

    it "renders remove checkboxes for stored logos only" do
      get :edit, params: {group_id: group.id, id: pass_definition.id}
      expect(response.body).to have_field("pass_definition[remove_logo_icon_de]", type: "checkbox")
      expect(response.body).not_to have_field("pass_definition[remove_logo_icon_fr]")
    end

    it "renders the name as title on show and edit page" do
      get :show, params: {group_id: group.id, id: pass_definition.id}
      expect(response.body).to have_css("h1", text: pass_definition.name)
      get :edit, params: {group_id: group.id, id: pass_definition.id}
      expect(response.body).to have_css("h1", text: pass_definition.name)
    end

    it "renders stored logos on show page" do
      get :show, params: {group_id: group.id, id: pass_definition.id}
      expect(response.body).to have_css("img[src*='banner.png']")
    end

    it "renders only the logos of the current locale on show page" do
      pass_definition.logo_banner_fr.attach(io: file_fixture("logo-banner.png").open,
        filename: "banner-fr.png", content_type: "image/png")
      get :show, params: {group_id: group.id, id: pass_definition.id, locale: :fr}
      expect(response.body).to have_css("img[src*='banner-fr.png']")
      expect(response.body).not_to have_css("img[src*='/banner.png']")
    end

    it "falls back to the logos of the default locale on show page" do
      get :show, params: {group_id: group.id, id: pass_definition.id, locale: :fr}
      expect(response.body).to have_css("img[src*='banner.png']")
    end
  end

  describe "GET #show" do
    it "denies show for layer_and_below_full" do
      sign_in(top_leader)
      expect { get :show, params: {group_id: group.id, id: pass_definitions(:top_layer_pass).id} }
        .to raise_error(CanCan::AccessDenied)
    end
  end

  describe "PATCH #update" do
    let!(:pass_definition) { Fabricate(:pass_definition, owner: group) }
    let(:params) do
      {
        group_id: group.id,
        id: pass_definition.id,
        pass_definition: {
          name: "Updated Name",
          description: "Updated description"
        }
      }
    end

    it "updates the pass definition" do
      sign_in(root)
      expect { patch :update, params: params }
        .to change { pass_definition.reload.name }.to("Updated Name")
    end

    it "removes a logo" do
      sign_in(root)
      pass_definition.logo_icon_fr.attach(upload("logo-icon.png"))
      params[:pass_definition][:remove_logo_icon_fr] = "1"
      expect { patch :update, params: params }
        .to change { pass_definition.reload.logo_icon_fr.attached? }.to(false)
    end

    it "denies update for layer_and_below_full" do
      sign_in(top_leader)
      expect { patch :update, params: params }
        .to raise_error(CanCan::AccessDenied)
    end
  end

  describe "DELETE #destroy" do
    let!(:pass_definition) { Fabricate(:pass_definition, owner: group) }

    it "destroys the pass definition" do
      sign_in(root)
      expect { delete :destroy, params: {group_id: group.id, id: pass_definition.id} }
        .to change { PassDefinition.count }.by(-1)
    end

    it "does not destroy the pass definition while passes are installed in a wallet" do
      sign_in(root)
      pass = Fabricate(:pass, pass_definition: pass_definition, person: top_leader)
      Fabricate(:wallets_pass_installation, pass: pass)
      expect { delete :destroy, params: {group_id: group.id, id: pass_definition.id} }
        .not_to change { PassDefinition.count }
      expect(flash[:alert]).to match(/solange Pässe in Wallets installiert sind/)
    end

    it "denies destroy for layer_and_below_full" do
      sign_in(top_leader)
      expect { delete :destroy, params: {group_id: group.id, id: pass_definition.id} }
        .to raise_error(CanCan::AccessDenied)
    end
  end

  def upload(filename)
    Rack::Test::UploadedFile.new(file_fixture(filename), "image/png")
  end
end
