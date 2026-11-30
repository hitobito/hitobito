# frozen_string_literal: true

#  Copyright (c) 2026, florist.ch. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# Invoices and period invoice templates store whether their prices include VAT. Their forms read
# this mode from the edited record via #prices_include_vat?, which including controllers define.
# The invoice config of the layer only provides the default for new records, so changing it
# does not affect existing invoices.
module VatInclusivePrices
  extend ActiveSupport::Concern

  included do
    helper_method :prices_include_vat?
  end

  private

  def default_prices_include_vat
    group.layer_group.invoice_config.prices_include_vat?
  end
end
