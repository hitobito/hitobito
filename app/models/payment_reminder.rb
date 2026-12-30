#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# == Schema Information
#
# Table name: payment_reminders
#
#  id                       :integer          not null, primary key
#  due_at                   :date             not null
#  level                    :integer
#  show_invoice_description :boolean          default(TRUE), not null
#  text                     :string
#  title                    :string
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  invoice_id               :integer          not null
#
# Indexes
#
#  index_payment_reminders_on_invoice_id  (invoice_id)
#
class PaymentReminder < ActiveRecord::Base
  attr_reader :ids

  belongs_to :invoice

  attr_readonly :due_at

  validates :level, inclusion: (1..3)

  validate :assert_invoice_remindable, on: :create
  validates :due_at, uniqueness: {scope: :invoice_id},
    timeliness: {after: :invoice_due_at, allow_blank: true, type: :date},
    if: :invoice_remindable?, on: :create

  after_create :update_invoice

  validates_by_schema

  delegate :due_at, :remindable?, to: :invoice, prefix: true

  scope :list, -> { order(:level) }

  def to_s
    I18n.l(due_at)
  end

  def group
    invoice.group
  end

  private

  def update_invoice
    invoice.update(state: :reminded, due_at: due_at,
      original_due_at: invoice.original_due_at || invoice.due_at)
  end

  def assert_invoice_remindable
    unless invoice_remindable?
      errors.add(:invoice, :invalid)
    end
  end
end
