# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito_sac_cas and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito

require "spec_helper"

describe RolesHelper do
  it "returns url_for if user has more than one role" do
    allow(helper)
      .to receive(:url_for)
      .and_return("/history")

    expect(helper.path_after_role_deletion([roles(:top_leader), roles(:bottom_member)])).to eq("/history")
  end

  it "returns path to root group if user has only one role" do
    expect(helper.path_after_role_deletion([roles(:top_leader)])).to eq(history_group_person_path(Group.root_id,
      roles(:top_leader).person_id))
  end
end
