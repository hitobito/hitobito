# frozen_string_literal: true

# Copyright (c) 2021-2026, hitobito AG. This file is part of
# hitobito and licensed under the Affero General Public License version 3
# or later. See the COPYING file at the top-level directory or at
# https ://github.com/hitobito/hitobito.

require "spec_helper"

describe SecondFactorAuthenticationController do
  let(:bottom_member) { people(:bottom_member) }
  let(:totp_authenticator) { People::OneTimePassword.new(@secret).send(:authenticator) }

  describe "TOTP" do
    before do
      session[:pending_second_factor_authentication] = "totp"
    end

    describe "create" do
      it "redirects to root if no second factor given" do
        session[:pending_two_factor_person_id] = bottom_member.id
        session.delete(:pending_second_factor_authentication)

        post :create

        expect(response).to redirect_to root_path
      end

      it "redirects to root if an invalid second factor given" do
        session[:pending_two_factor_person_id] = bottom_member.id
        session.delete(:pending_second_factor_authentication)

        post :create, params: {second_factor: "trust-me-bro"}

        expect(response).to redirect_to root_path
      end

      it "redirects to root if no two factor authentication is pending" do
        post :create

        expect(response).to redirect_to root_path
      end

      it "redirects to root if person locked" do
        bottom_member.lock_access!

        session[:pending_two_factor_person_id] = bottom_member.id

        post :create

        expect(response).to redirect_to root_path
        expect(flash[:alert]).to include("Dein Account ist für 1 Stunde gesperrt")
      end

      context "as not signed in person" do
        context "when registered" do
          before do
            @secret = People::OneTimePassword.generate_secret

            bottom_member.two_factor_authentication = :totp
            bottom_member.two_fa_secret = @secret
            bottom_member.save!

            session[:pending_two_factor_person_id] = bottom_member.id

            expect(bottom_member.two_factor_authentication).to eq("totp")
            expect(bottom_member.two_fa_secret).to eq(@secret)
            expect(bottom_member.two_factor_authentication_registered?).to be(true)
            expect(controller.send(:current_person)).to be_nil
          end

          it "signs in with correct TOTP code" do
            post :create, params: {second_factor_code: totp_authenticator.now}

            expect(response).to redirect_to root_path

            bottom_member.reload

            expect(bottom_member.two_factor_authentication).to eq("totp")
            expect(bottom_member.two_fa_secret).to eq(@secret)
            expect(bottom_member.two_factor_authentication_registered?).to be(true)
            expect(controller.send(:current_person)).to eq(bottom_member)
          end

          it "generates remember me cookie when remember me is active" do
            session[:remember_me] = true

            post :create, params: {second_factor_code: totp_authenticator.now}

            expect(response).to redirect_to root_path

            expect(cookies[:remember_person_token]).to be_a String
          end

          it "does not sign in with incorrect TOTP code" do
            post :create, params: {second_factor_code: totp_authenticator.now.to_i - 1}

            expect(response).to redirect_to new_users_second_factor_path(second_factor: "totp")

            bottom_member.reload

            expect(bottom_member.two_factor_authentication).to eq("totp")
            expect(bottom_member.two_fa_secret).to eq(@secret)
            expect(bottom_member.two_factor_authentication_registered?).to be(true)
            expect(controller.send(:current_person)).to be_nil
          end

          it "does not sign in without TOTP code" do
            post :create, params: {person: {second_factor_code: totp_authenticator.now}}

            expect(response).to redirect_to new_users_second_factor_path(second_factor: "totp")
            expect(controller.send(:current_person)).to be_nil
          end

          it "does not generate remember me cookie when remember me is inactive" do
            post :create, params: {second_factor_code: totp_authenticator.now.to_i - 1}

            expect(response).to redirect_to new_users_second_factor_path(second_factor: "totp")

            expect(cookies[:remember_person_token]).to be_nil
          end
        end

        context "when unregistered" do
          before do
            bottom_member.update!(two_factor_authentication: :totp)

            session[:pending_two_factor_person_id] = bottom_member.id

            @secret = People::OneTimePassword.generate_secret

            session[:pending_totp_secret] = @secret

            expect(bottom_member.two_factor_authentication).to eq("totp")
            expect(bottom_member.encrypted_two_fa_secret).to be_nil
            expect(bottom_member.two_factor_authentication_registered?).to be(false)
            expect(controller.send(:current_person)).to be_nil
          end

          it "registers TOTP with correct code and signs in" do
            post :create, params: {second_factor_code: totp_authenticator.now}

            expect(response).to redirect_to root_path

            bottom_member.reload

            expect(bottom_member.two_factor_authentication).to eq("totp")
            expect(bottom_member.two_fa_secret).to eq(@secret)
            expect(bottom_member.two_factor_authentication_registered?).to be(true)
            expect(controller.send(:current_person)).to eq(bottom_member)
          end

          it "does not register TOTP with incorrect code and does not sign in" do
            post :create, params: {second_factor_code: totp_authenticator.now.to_i - 1}

            expect(response).to redirect_to new_users_second_factor_path(second_factor: "totp")

            bottom_member.reload

            expect(bottom_member.two_factor_authentication).to eq("totp")
            expect(bottom_member.encrypted_two_fa_secret).to be_nil
            expect(bottom_member.two_factor_authentication_registered?).to be(false)
            expect(controller.send(:current_person)).to be_nil
          end
        end
      end

      context "as signed in person" do
        before do
          sign_in bottom_member

          @secret = People::OneTimePassword.generate_secret

          session[:pending_totp_secret] = @secret

          expect(bottom_member.two_factor_authentication).to be_nil
          expect(bottom_member.encrypted_two_fa_secret).to be_nil
        end

        it "registers TOTP with correct code" do
          session[:pending_two_factor_person_id] = bottom_member.id

          post :create, params: {second_factor_code: totp_authenticator.now}

          bottom_member.reload

          expect(response).to redirect_to root_path

          expect(bottom_member.two_factor_authentication).to eq("totp")
          expect(bottom_member.two_fa_secret).to eq(@secret)
          expect(bottom_member.two_factor_authentication_registered?).to be(true)
        end

        it "does not register TOTP with incorrect code" do
          session[:pending_two_factor_person_id] = bottom_member.id

          post :create, params: {second_factor_code: totp_authenticator.now.to_i - 1}

          bottom_member.reload

          expect(response).to redirect_to new_users_second_factor_path(second_factor: "totp")

          expect(bottom_member.two_factor_authentication).to be_nil
          expect(bottom_member.encrypted_two_fa_secret).to be_nil
          expect(bottom_member.two_factor_authentication_registered?).to be(false)
          expect(flash[:alert]).to include("One-Time Code inkorrekt")
        end

        context "with registered totp" do
          let(:old_secret) { People::OneTimePassword.generate_secret }

          before do
            bottom_member.update!(two_factor_authentication: :totp, two_fa_secret: old_secret)
          end

          it "replaces it with the pending secret when the code is correct" do
            post :create, params: {second_factor_code: totp_authenticator.now}

            expect(bottom_member.reload.two_fa_secret).to eq(@secret)
          end

          it "keeps it when the code is incorrect" do
            post :create, params: {second_factor_code: totp_authenticator.now.to_i - 1}

            expect(bottom_member.reload.two_fa_secret).to eq(old_secret)
          end

          it "redirects back to setup with second factor param when the code is incorrect" do
            session.delete(:pending_second_factor_authentication)

            post :create, params: {second_factor: "totp",
                                   second_factor_code: totp_authenticator.now.to_i - 1}

            expect(response).to redirect_to new_users_second_factor_path(second_factor: "totp")
            expect(flash[:alert]).to include("One-Time Code inkorrekt")
          end
        end
      end
    end
  end
end
