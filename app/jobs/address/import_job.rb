#  Copyright (c) 2012-2020, Die Mitte. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class Address::ImportJob < RecurringJob
  run_every 6.months

  def perform_internal
    return unless configured?

    Address::Importer.new.run
  end

  def configured?
    Settings.addresses.url.present? && Settings.addresses.token.present?
  end
end
