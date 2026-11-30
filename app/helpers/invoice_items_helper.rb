# frozen_string_literal: true

#  Copyright (c) 2022-2026, Schweizer Blasmusikverband. This file is part of
#  hitobito_sjas and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito_sbv.

module InvoiceItemsHelper
  # The unit cost field of forms, depending on the VAT mode of the edited record
  def unit_cost_attr
    prices_include_vat? ? :unit_cost_gross : :unit_cost
  end

  # Records entered without VAT have no gross unit cost, so it is derived from the net one
  def unit_cost_gross_value(record)
    record.unit_cost_gross || Invoice::VatInclusivePrice.gross(record.unit_cost, record.vat_rate)
  end

  def invoice_item_dynamic_cost_parameter_object(invoice_item)
    finalized_hash = {}
    invoice_item.dynamic_cost_parameter_definitions.each do |key, type|
      finalized_hash[key] = nil
      finalized_hash["#{key}_type"] = type
    end
    OpenStruct.new(finalized_hash.merge(invoice_item.dynamic_cost_parameters))
  end
end
