#  Copyright (c) 2012-2026, Die Mitte Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# Create actual invoices for a given invoice list.
#
# The main worker method is #create_invoices.
# The invoice list is updated with success/failure counts.
# Failures are invoices with specific validation errors.
# An invoice with no items or a total of zero will result
# in the invoice not being saved, but still reporting
# success, because it is not an issue with an individual
# invoice.
class Invoice::BatchCreate
  attr_reader :invoice_run, :current_user, :invoice, :results, :invalid

  def self.call(invoice_run, current_user, limit = InvoiceRunsController::LIMIT_CREATE)
    if invoice_run.recipients(current_user).count < limit
      create(invoice_run, current_user)
    else
      create_async(invoice_run, current_user)
    end
  end

  def self.create(invoice_run, current_user)
    Invoice::BatchCreate.new(invoice_run, current_user).call
  end

  def self.create_async(invoice_run, current_user)
    Invoice::BatchCreateJob.new(invoice_run.id, current_user.id,
      invoice_run.invoice_parameters).enqueue!
  end

  def initialize(invoice_run, current_user, people = nil)
    @invoice_run = invoice_run
    @current_user = current_user
    @invoice = invoice_run.invoice
    @people = people # used by Messages::LetterWithInvoiceDispatch#batch_create
    @results = []
    @invalid = []
  end

  def call
    create_invoices
    invoice_run.update_total
  end

  private

  def create_invoices
    recipients.each_slice(1000) do |slice|
      slice.each do |receiver|
        success = create_invoice(receiver)
        invalid << receiver.id unless success
        results << !!success
      end

      update_invoice_run
    end
  end

  # Creates a clone of the invoice_run invoice for the given recipient
  # and saves it.
  def create_invoice(recipient)
    LocaleSetter.with_locale(person: recipient) do
      invoice_attrs = invoice.attributes.merge(run_texts).merge(
        creator_id: invoice_run.creator_id,
        invoice_run_id: invoice_run.id,
        group: invoice_run.group,
        recipient: recipient
      )
      invoice = Invoice.new(invoice_attrs)
      add_invoice_items(invoice, recipient)
      save_invoice(invoice)
    end
  end

  def run_texts
    InvoiceRun.translated_attribute_names.index_with do |attr|
      invoice_run.public_send(attr) || invoice.public_send(attr)
    end.stringify_keys
  end

  # Creates clones of all invoice items on the invoice_run invoice
  # and adds them to the invoice.
  def add_invoice_items(invoice, recipient)
    invoice.invoice_items = invoice_run.invoice.invoice_items.map do |template_item|
      item = invoice.invoice_items.build(template_item.attributes.compact_blank)
      item.invoice = invoice
      set_dynamic_cost_parameters(item, recipient)
      item if item.recalculate.valid?
    end.compact
  end

  def set_dynamic_cost_parameters(item, recipient)
    return unless item.dynamic

    item.dynamic_cost_parameters[:recipient_id] = recipient.id
    item.dynamic_cost_parameters[:group_id] = invoice_run.group.layer_group.id
  end

  def save_invoice(invoice)
    # In some cases, e.g. no invoice items present, we don't want to create the invoice,
    # but still report successful processing of the recipient.
    return true unless save_invoice?(invoice)

    Invoice.transaction do
      invoice.save!
      persist_processed_subjects(invoice)

      true
    rescue ActiveRecord::RecordInvalid
      # The recipient's own data does not allow an invoice, usually an incomplete address
      raise ActiveRecord::Rollback
    rescue => e
      report_unexpected_error(e, invoice)
      raise ActiveRecord::Rollback
    end
  end

  def persist_processed_subjects(invoice)
    invoice.invoice_items
      .select { |item| item.is_a?(Invoice::PeriodItem) }
      .filter_map { |item| item.subjects.uniq.presence }
      .each { |subjects| InvoiceRun::ProcessedSubject.insert_all!(subjects) }
  end

  def report_unexpected_error(error, invoice)
    Sentry.capture_exception(error, logger: "invoice_batch_create", extra: {
      invoice_run_id: invoice_run.id,
      group_id: invoice_run.group_id,
      recipient_type: invoice.recipient_type,
      recipient_id: invoice.recipient_id
    })
  end

  def save_invoice?(invoice)
    # Invoice must contain some items, otherwise we silently skip saving the invoice
    return false if invoice.invoice_items.empty?

    if invoice.invoice_items.any? { |item| item.is_a?(Invoice::PeriodItem) }
      # Period invoices with only zero cost items are not persisted. See also
      # https://github.com/hitobito/hitobito/issues/3753
      invoice.invoice_items.map(&:cost).any?(&:nonzero?)
    else
      # If no dynamic items are present, a zero total is allowed. See also
      # https://github.com/hitobito/hitobito_die_mitte/issues/148
      true
    end
  end

  def update_invoice_run
    invoice_run.update(recipients_processed: results.count(true), invalid_recipient_ids: invalid)
  end

  def recipients
    @people || invoice_run.recipients(current_user)
  end
end
