# frozen_string_literal: true

#  Copyright (c) 2024-2024, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

RSpec.describe "GET /oidc/logout", type: :request do
  let(:scopes) { "openid with_roles" }
  let(:application) { Fabricate(:application, scopes: scopes) }
  let(:person) { people(:bottom_member) }
  let(:token) { Fabricate(:access_token, application: application, scopes: scopes, resource_owner_id: person.id) }

  context "without id token" do
    it "fails with HTTP 422 (unprocessable_content)" do
      get "/oidc/logout"
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to eq "failed to process token"
    end
  end

  context "with id token" do
    let(:id_token) { Doorkeeper::OpenidConnect::IdToken.new(token) }

    let(:key) { OpenSSL::PKey::RSA.generate(2048) }

    before do
      allow(Doorkeeper::OpenidConnect.configuration).to receive(:signing_key).and_return(key.to_s)
      allow(Doorkeeper::OpenidConnect.configuration).to receive(:signing_algorithm).and_return(:rs256)
      # rubocop:todo Layout/LineLength
      allow(Doorkeeper::OpenidConnect.configuration).to receive(:resource_owner_from_access_token).and_return(->(_token) {
        # rubocop:enable Layout/LineLength
        person
      })
    end

    it "GET#destroy destroys token and redirects to new_person_session_url" do
      get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token}
      expect { token.reload }.to raise_error(ActiveRecord::RecordNotFound)
      expect(response).to redirect_to new_person_session_url(oauth: true)
    end

    it "POST#destroy destroys token and redirects to new_person_session_url" do
      post "/oidc/logout", params: {id_token_hint: id_token.as_jws_token}
      expect { token.reload }.to raise_error(ActiveRecord::RecordNotFound)
      expect(response).to redirect_to new_person_session_url(oauth: true)
    end

    it "destroys all associated access tokens" do
      other = Fabricate(:access_token, application: application, scopes: scopes, resource_owner_id: person.id)
      get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token}
      expect { token.reload }.to raise_error(ActiveRecord::RecordNotFound)
      expect { other.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "destroys all associated access tokens" do
      other = Fabricate(:access_token, application: application, scopes: scopes, resource_owner_id: person.id)
      get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token}
      expect { token.reload }.to raise_error(ActiveRecord::RecordNotFound)
      expect { other.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "clears remember_person_token cookie" do
      password = "cNb@X7fTdiU4sWCMNos3gJmQV_d9e9"
      person.update!(password: password)
      post "/users/sign_in", params: {person: {login_identity: person.email, password: password, remember_me: "1"}}
      expect(response.cookies).to have_key("remember_person_token")
      get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token}
      expect(response.cookies).not_to have_key("remember_person_token")
    end

    it "does not destroy tokens associated with another application" do
      other_application = Fabricate(:application, scopes: scopes)
      other = Fabricate(:access_token, application: other_application, scopes: scopes, resource_owner_id: person.id)
      get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token}
      expect { token.reload }.to raise_error(ActiveRecord::RecordNotFound)
      expect { other.reload }.not_to raise_error
    end

    it "redirects to supplied url" do
      application.update!(redirect_uri: "https://example.com")
      get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token, post_logout_redirect_uri: "https://example.com"}
      expect { token.reload }.to raise_error(ActiveRecord::RecordNotFound)
      expect(response).to redirect_to "https://example.com"
    end

    it "redirects to any of the registered redirect uris" do
      application.update!(redirect_uri: "https://app.com/callback\nhttps://example.com")
      get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token, post_logout_redirect_uri: "https://example.com"}
      expect(response).to redirect_to "https://example.com"
    end

    it "redirects to new_person_session_url if supplied url is not registered for the client" do
      get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token, post_logout_redirect_uri: "https://evil.example"}
      expect { token.reload }.to raise_error(ActiveRecord::RecordNotFound)
      expect(response).to redirect_to new_person_session_url(oauth: true)
    end

    it "does not redirect to a url registered for another client" do
      Fabricate(:application, redirect_uri: "https://evil.example")
      get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token, post_logout_redirect_uri: "https://evil.example"}
      expect(response).to redirect_to new_person_session_url(oauth: true)
    end

    it "does not redirect to a registered url with an appended host" do
      application.update!(redirect_uri: "https://example.com")
      get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token, post_logout_redirect_uri: "https://example.com.evil.example"}
      expect(response).to redirect_to new_person_session_url(oauth: true)
    end

    describe "with a forged id token" do
      let(:claims) { {sub: person.id.to_s, aud: application.uid} }

      it "does not destroy tokens when signed with another key" do
        forged = JWT.encode(claims, OpenSSL::PKey::RSA.generate(2048), "RS256")
        get "/oidc/logout", params: {id_token_hint: forged}
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to eq "failed to process token"
        expect { token.reload }.not_to raise_error
      end

      it "does not destroy tokens when unsigned" do
        forged = JWT.encode(claims, nil, "none")
        get "/oidc/logout", params: {id_token_hint: forged}
        expect(response).to have_http_status(:unprocessable_content)
        expect { token.reload }.not_to raise_error
      end

      it "does not forget the person when signature is invalid" do
        person.remember_me!
        forged = JWT.encode(claims, OpenSSL::PKey::RSA.generate(2048), "RS256")
        get "/oidc/logout", params: {id_token_hint: forged}
        expect(person.reload.remember_created_at).to be_present
      end
    end

    describe "state param" do
      before { application.update!(redirect_uri: "https://example.com\nhttps://example.com?foo=bar") }

      it "includes state param in redirection request" do
        get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token, post_logout_redirect_uri: "https://example.com", state: :foo}
        expect { token.reload }.to raise_error(ActiveRecord::RecordNotFound)
        expect(response).to redirect_to "https://example.com?state=foo"
      end

      it "adds state param in redirection request" do
        get "/oidc/logout", params: {id_token_hint: id_token.as_jws_token, post_logout_redirect_uri: "https://example.com?foo=bar", state: :foo}
        expect { token.reload }.to raise_error(ActiveRecord::RecordNotFound)
        expect(response).to redirect_to "https://example.com?foo=bar&state=foo"
      end
    end
  end
end
