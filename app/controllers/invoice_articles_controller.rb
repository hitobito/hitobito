#  Copyright (c) 2017-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class InvoiceArticlesController < SimpleCrudController
  include VatInclusivePrices

  respond_to :json, only: [:show]

  self.nesting = Group

  self.permitted_attrs =
    [:number, :name, :description, :category, :unit_cost, :unit_cost_gross, :vat_rate,
      :cost_center, :account]

  self.sort_mappings = {
    name: "invoice_article_translations.name",
    description: "invoice_article_translations.description"
  }

  # Provides both unit costs, so the invoice form can take the one matching its VAT mode
  def show
    render json: entry.as_json.merge("unit_cost_gross" => helpers.unit_cost_gross_value(entry))
  end

  private

  def group = parent

  # Articles do not belong to an invoice, so their form follows the setting of the layer
  def prices_include_vat? = default_prices_include_vat

  def authorize_class
    authorize!(:index_issued_invoices, parent)
  end
end
