# frozen_string_literal: true

#  Copyright (c) 2026, Hitobito AG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "rails_helper"

RSpec.describe MailingListResource, type: :resource do
  let(:mailing_list) { mailing_lists(:leaders) }
  let(:data) { jsonapi_data[0] }

  before do
    params[:filter] = {id: {eq: mailing_list.id}}
    params[:extra_fields] = {mailing_lists: "subscribers"}
    render
  end

  context "as a person without subscription export rights" do
    let(:person) { Fabricate(:person) }

    it "hides subscribers" do
      expect(data.attributes["subscribers"]).to be_nil
    end
  end

  context "as a person with subscription export rights" do
    let(:person) { people(:top_leader) }

    it "shows subscribers" do
      expect(data.attributes["subscribers"]).not_to be_nil
    end
  end
end
