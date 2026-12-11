# frozen_string_literal: true

#  Copyright (c) 2012-2021, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Person::TopController do
  let(:top_leader) { people(:top_leader) }

  before { sign_in(top_leader) }

  context "GET show" do
    context "html" do
      it "keeps flash, does not add .html to url" do
        get :show, params: {id: top_leader.id}
        is_expected.to redirect_to(group_person_path(top_leader.primary_group_id, top_leader.id, format: nil))
      end

      it "does not add explicit .html to url" do
        get :show, params: {id: top_leader.id}, format: :html
        is_expected.to redirect_to(group_person_path(top_leader.primary_group_id, top_leader.id, format: nil))
      end
    end

    context "turbo stream" do
      it "does not add the format of the accept header to url" do
        request.headers["Accept"] = "text/vnd.turbo-stream.html, text/html, application/xhtml+xml"
        get :show, params: {id: top_leader.id}
        is_expected.to redirect_to(group_person_path(top_leader.primary_group_id, top_leader.id))
      end
    end

    context "json" do
      it "keeps explicit format in url" do
        get :show, params: {id: top_leader.id}, format: :json
        is_expected.to redirect_to(group_person_path(top_leader.primary_group_id, top_leader.id, format: :json))
      end
    end
  end
end
