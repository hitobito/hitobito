# frozen_string_literal: true

#  Copyright (c) 2022-2026, Schweizer Wanderwege. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class Invoices::RecalculateController < ApplicationController
  include VatInclusivePrices

  respond_to :js
  before_action :authorize_action
  helper_method :entry

  def new
  end

  private

  def entry
    @entry ||= build_entry
  end

  def build_entry
    invoice = Invoice.new

    invoice.attributes = permitted_params

    invoice.group = group
    persisted_dynamic_items.reject(&:marked_for_destruction?).each do |item|
      invoice.invoice_items << item
    end
    invoice
  end

  def permitted_params
    items_attributes = invoice_params[:invoice_items_attributes]
    persisted_dynamic_item_ids = persisted_dynamic_items.map { |item| item.id.to_s }

    items_attributes&.reject! { |_, item| persisted_dynamic_item_ids.include?(item[:id]) }
    items_attributes&.each_value { |item| item.delete("id") }
    convert_unit_costs_to_net(items_attributes)

    invoice_params
  end

  def invoice_params
    @invoice_params ||= begin
      invoice_params = params.dig(:invoice_run, :invoice) || params[:invoice]
      invoice_params ? invoice_params.permit(InvoicesController.permitted_attrs) : {}
    end
  end

  def persisted_dynamic_items
    @persisted_dynamic_items ||=
      InvoiceItem.joins(:invoice).where(invoices: {group_id: group.id}, id: item_attrs_by_id.keys)
        .select(&:dynamic)
        .each { |item| assign_item_attributes(item, item_attrs_by_id[item.id]) }
  end

  def item_attrs_by_id
    @item_attrs_by_id ||= invoice_params.fetch(:invoice_items_attributes, {}).values
      .select { |attrs| attrs[:id].present? }
      .index_by { |attrs| attrs[:id].to_i }
  end

  def assign_item_attributes(item, attrs)
    item.attributes = attrs.except(:id, :_destroy)
    item.mark_for_destruction if ActiveModel::Type::Boolean.new.cast(attrs[:_destroy])
  end

  def group
    @group ||= Group.find(params[:group_id])
  end

  def authorize_action
    authorize!(:index_issued_invoices, group)
  end
end
