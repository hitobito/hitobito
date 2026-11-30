#  Copyright (c) 2026, florist.ch. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class AddVatInclusiveUnitCosts < ActiveRecord::Migration[8.1]
  def change
    add_column :invoices, :prices_include_vat, :boolean, null: false, default: false
    add_column :period_invoice_templates, :prices_include_vat, :boolean,
      null: false, default: false
    add_column :invoice_items, :unit_cost_gross, :decimal, precision: 12, scale: 2
    add_column :invoice_articles, :unit_cost_gross, :decimal, precision: 12, scale: 2
  end
end
