# frozen_string_literal: true

#  Copyright (c) 2024, Schweizer Alpen-Club. This file is part of
#  hitobito_sac_cas and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito_sac_cas

module ApplicationMarketHelper
  def application_market_application_link(group, event, participation)
    application_market_confirm_link(icon("arrow-left"), group, event, participation, :put)
  end

  def application_market_participant_link(group, event, participation)
    application_market_confirm_link(icon("arrow-right"), group, event, participation, :delete)
  end

  private

  def application_market_confirm_link(label, group, event, participation, method)
    link_to(label,
      confirm_participant_group_event_application_market_path(group, event, participation, method:),
      data: {turbo: true, turbo_stream: true})
  end
end
