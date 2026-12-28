#  Copyright (c) 2026, BdP and DPSG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# == Schema Information
#
# Table name: period_invoice_templates
#
#  id                    :bigint           not null, primary key
#  end_on                :date
#  name                  :string           not null
#  recipient_source_type :string
#  start_on              :date             not null
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  group_id              :bigint           not null
#  recipient_source_id   :integer
#
# Indexes
#
#  index_period_invoice_templates_on_group_id          (group_id)
#  index_period_invoice_templates_on_recipient_source  (recipient_source_type,recipient_source_id)
#
class PeriodInvoiceTemplate < ActiveRecord::Base
  belongs_to :group

  has_many :invoice_runs, dependent: :nullify
  belongs_to :recipient_source, polymorphic: true, validate: true, autosave: true

  has_many :items, dependent: :destroy, class_name: "PeriodInvoiceTemplate::Item",
    inverse_of: :period_invoice_template
  accepts_nested_attributes_for :recipient_source
  accepts_nested_attributes_for :items, allow_destroy: true

  validates :name, :start_on, :items, presence: true
  validates_date :end_on,
    allow_blank: true,
    on_or_after: :start_on,
    on_or_after_message: :must_be_later_than_start_on,
    if: -> { start_on.present? }

  validate :assert_valid_recipient_source
  validate :assert_changes_to_recipient_source_allowed

  def to_s
    name
  end

  # Custom builder method for the polymorphic recipient_source association.
  #
  # accepts_nested_attributes_for does not work out of the box with polymorphic
  # belongs_to associations because it cannot determine which class to instantiate.
  # This method is automatically called by Rails when processing nested attributes
  # (via recipient_source_attributes=) and handles the instantiation of the correct
  # recipient_source type (GroupsFilter, PeopleFilter, etc.) based on the :type parameter.
  def build_recipient_source(params)
    unless InvoiceRun::RECIPIENT_TYPES.include?(params[:type])
      errors.add("recipient_source.type")
      return
    end
    type = params.delete(:type).constantize
    self.recipient_source ||= type.new(params)
    self.recipient_source.attributes = params
  end

  # Meant to be overridden in wagons, the first type is selected by default
  def recipient_group_types = group.class.child_types

  def recipient_group_type
    return recipient_source.group_type.safe_constantize if recipient_source.is_a?(GroupsFilter)
    group.class
  end

  def duplicate
    self.class.build(attributes_for_duplicate).tap do |period|
      items.each do |item|
        period.items.build(item.attributes.except("id", "created_at", "updated_at"))
      end
    end
  end

  private

  def attributes_for_duplicate
    new_start_on = end_on ? end_on + 1.day : Time.zone.today
    new_end_on = compute_new_end_on(new_start_on) if end_on

    attributes.except("id", "start_on", "end_on")
      .merge(start_on: new_start_on, end_on: new_end_on)
      .symbolize_keys
  end

  def compute_new_end_on(new_start_on) # rubocop:disable Metrics/AbcSize
    months = (new_start_on.year - start_on.year) * 12 + new_start_on.month - start_on.month

    if months > 0 && start_on.months_since(months) == new_start_on
      new_start_on.months_since(months) - 1.day
    else
      new_start_on + (end_on - start_on).to_i.days
    end
  end

  def assert_valid_recipient_source
    if recipient_source.instance_of?(::GroupsFilter)
      unless recipient_group_types.map(&:name).include?(recipient_source.group_type)
        recipient_source.errors.add(:group_type)
        errors.add(:recipient_source)
      end
    end
  end

  def assert_changes_to_recipient_source_allowed
    if recipient_source&.changes_to_save.present? && invoice_runs.any?
      errors.add(:recipient_source, :readonly_due_to_existing_invoice_runs)
    end
  end
end
