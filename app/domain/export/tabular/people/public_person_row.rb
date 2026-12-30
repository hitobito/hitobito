#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

module Export::Tabular::People
  class PublicPersonRow < PersonRow
    private

    def value_for(attr)
      permitted?(attr) ? super : I18n.t("global.not_allowed")
    end

    def filtered_accounts(accounts)
      accounts.select(&:public?)
    end
  end
end
