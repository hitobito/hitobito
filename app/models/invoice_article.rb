#  Copyright (c) 2017-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# == Schema Information
#
# Table name: invoice_articles
#
#  id              :integer          not null, primary key
#  account         :string
#  category        :string
#  cost_center     :string
#  description     :text
#  name            :string
#  number          :string
#  unit_cost       :decimal(12, 2)
#  unit_cost_gross :decimal(12, 2)
#  vat_rate        :decimal(5, 2)
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  group_id        :integer          not null
#
# Indexes
#
#  index_invoice_articles_on_number_and_group_id  (number,group_id) UNIQUE
#
class InvoiceArticle < ActiveRecord::Base
  include Globalized

  translates :name, :description

  belongs_to :group

  validates :name, presence: true, uniqueness: {scope: :group_id, case_sensitive: false}
  validates :number, presence: true, uniqueness: {scope: :group_id, case_sensitive: false}
  validates :unit_cost, money: true, allow_nil: true, if: -> { unit_cost_gross.nil? }
  validates :unit_cost_gross, money: true, allow_nil: true

  validates_by_schema

  # Articles of layers with prices including VAT store the entered gross unit cost.
  # The net unit cost is derived from it, see InvoiceItem.
  before_validation :derive_unit_cost_from_gross

  def self.categories
    pluck(:category).uniq
  end

  def self.cost_centers
    pluck(:cost_center).uniq
  end

  def self.accounts
    pluck(:account).uniq
  end

  def to_s
    [number, name].compact.join(" - ")
  end

  private

  def derive_unit_cost_from_gross
    return if unit_cost_gross.nil?

    self.unit_cost = Invoice::VatInclusivePrice.net(unit_cost_gross, vat_rate)
  end
end
