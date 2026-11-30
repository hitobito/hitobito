# frozen_string_literal: true

#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# == Schema Information
#
# Table name: invoice_items
#
#  id                      :integer          not null, primary key
#  account                 :string
#  cost                    :decimal(12, 2)
#  cost_center             :string
#  count                   :integer          default(1)
#  description             :text
#  dynamic_cost_parameters :text
#  name                    :string
#  type                    :string           default("InvoiceItem"), not null
#  unit_cost               :decimal(12, 2)
#  unit_cost_gross         :decimal(12, 2)
#  vat_rate                :decimal(5, 2)
#  invoice_id              :integer          not null
#
# Indexes
#
#  index_invoice_items_on_invoice_id  (invoice_id)
#
class InvoiceItem < ActiveRecord::Base
  include Globalized
  include FindableByOrderedIdList

  # used to map declassified type string to class constant
  class_attribute :type_mappings

  self.ignored_columns += [FullTextSearchable::SEARCH_COLUMN]
  self.list_alphabetically = false

  self.type_mappings = {}

  # Used to mark as dynamically calculated.
  class_attribute :dynamic
  self.dynamic = false

  # Allows to define the parameters for dynamic cost calculation.
  # These will also be rendered as an input on the invoice_run form.
  # Example:
  # self.dynamic_cost_parameter_definitions = {
  #   defined_at: :date
  # }
  class_attribute :dynamic_cost_parameter_definitions
  self.dynamic_cost_parameter_definitions = {}

  translates :name, :description

  before_validation :derive_unit_cost_from_gross
  before_update :recalculate, if: :count_or_unit_cost_changed?
  after_update :recalculate_invoice!
  after_destroy :recalculate_invoice!

  belongs_to :invoice
  has_many :processed_subjects, class_name: "InvoiceRun::ProcessedSubject", foreign_key: "item_id",
    inverse_of: :item, dependent: :destroy

  delegate :group, to: :invoice # required for abilities

  validates :name, presence: true
  validates :unit_cost, money: true, allow_nil: true, unless: :calculated_from_gross?
  validates :unit_cost_gross, money: true, allow_nil: true
  validates :unit_cost, presence: true, unless: :dynamic
  validates :count, presence: true, unless: :dynamic

  serialize :dynamic_cost_parameters, type: Hash, coder: YAML

  class << self
    def all_types
      [InvoiceItem] + type_mappings.values
    end

    def add_type_mapping(declassified_string, klass)
      type_mappings[declassified_string] = klass
    end
  end

  def to_s
    "#{name}: #{total} (#{cost} / #{vat})"
  end

  def total
    recalculate unless cost

    cost&.+ vat
  end

  def recalculate
    if dynamic
      self[:cost] = dynamic_cost unless destroyed?
    else
      self[:cost] = static_cost unless destroyed?
    end

    self
  end

  # On invoices with prices including VAT, the entered gross unit cost is stored and the cost
  # is calculated from the gross amount, so rounding differences are not multiplied by the
  # count. The net unit cost is only derived for display. Items without a gross unit cost,
  # e.g. created through the API, are calculated from the net unit cost as usual.
  def calculated_from_gross?
    !!invoice&.prices_include_vat? && !unit_cost_gross.nil?
  end

  def recalculate_invoice!
    invoice.recalculate!
  end

  def recalculate!
    recalculate.save!

    recalculate_invoice!
  end

  def vat
    recalculate unless cost

    vat_rate ? cost&.*(vat_rate / 100) : 0
  end

  def count_or_unit_cost_changed?
    count_changed? || unit_cost_changed? || unit_cost_gross_changed? || vat_rate_changed?
  end

  private

  def static_cost
    if calculated_from_gross? && count
      Invoice::VatInclusivePrice.net(unit_cost_gross * count, vat_rate)
    elsif unit_cost && count
      unit_cost * count
    else
      0
    end
  end

  # Dynamic items get their net unit cost from the template item instead.
  def derive_unit_cost_from_gross
    return if dynamic || !calculated_from_gross?

    self.unit_cost = Invoice::VatInclusivePrice.net(unit_cost_gross, vat_rate)
  end
end
