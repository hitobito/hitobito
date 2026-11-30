#  Copyright (c) 2017-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class InvoiceRunsController < CrudController # rubocop:disable Metrics/ClassLength
  include YearBasedPaging
  include VatInclusivePrices

  LIMIT_CREATE = 100

  self.remember_params = [:year]

  self.nesting = Group
  self.permitted_attrs = [
    :recipient_source_id,
    :recipient_source_type,
    :title,
    :description,
    :payment_information,
    invoice: [
      :payment_purpose,
      :hide_total,
      :issued_at,
      :shipping_method, :pp_post, :prices_include_vat,
      invoice_items_attributes: [
        :name,
        :description,
        :cost_center,
        :account,
        :unit_cost,
        :unit_cost_gross,
        :vat_rate,
        :count,
        :type,
        :_destroy
      ]
    ]
  ]

  respond_to :js, only: [:new]

  helper_method :cancel_url, :group

  def new
    assign_attributes
    assign_payment_information_from_config
    session[:invoice_referer] = request.referer
  end

  def create # rubocop:todo Metrics/AbcSize
    assign_attributes

    if entry.valid? && entry.save
      Invoice::BatchCreate.call(entry, current_user, LIMIT_CREATE)
      message = flash_message_create(count: entry.recipients(current_user).count,
        title: entry.title)
      params[:invoice_run_id] = entry.id  # NOTE: make return_path behave as expected
      redirect_to return_path, notice: message
      session.delete :invoice_referer
    else
      render :new, status: :unprocessable_content
    end
  end

  def update
    authorize!(:update, entry)

    batch_update = Invoice::BatchUpdate.new(invoices.includes(:recipient), sender)
    batch_result = batch_update.call
    redirect_to return_path, batch_result.to_options
  end

  # rubocop:disable Rails/SkipsModelValidations
  # NOTE: quite suprisingly, this destroy cancels invoices within the run.
  # The destroy of the run itself is handled by invoice_runs/destroy controller
  def destroy
    count = InvoiceRun.transaction do
      cancel_all_invoices.tap do
        entry.update_total
      end
    end
    params[:invoice_run_id] = entry.id  # NOTE: make return_path behave as expected
    key = (count > 0) ? :notice : :alert
    redirect_to(return_path, key => flash_message(count: count))
  end

  def show
    redirect_to group_invoices_path(group)
  end

  private

  def entry
    model_ivar_get || model_ivar_set(params[:invoice_run_id] ? find_entry : build_entry)
  end

  def find_entry
    group.invoice_runs.find(params[:invoice_run_id])
  end

  def list_entries
    super.includes(:recipient_source).list.where(created_at: year_filter).then do |scope|
      parents.any?(PeriodInvoiceTemplate) ? scope : scope.standalone
    end
  end

  def return_path # rubocop:todo Metrics/AbcSize,Metrics/MethodLength
    invoice_run_id = params[:invoice_run_id].presence
    if params[:singular]
      if invoice_run_id
        invoice_run_invoice_path(invoice_run_id, invoices.first.id)
      else
        group_invoice_path(group, invoices.first)
      end
    elsif params.dig(:invoice_run, :recipient_source_id)
      group_invoice_runs_path(group)
    elsif invoice_run_id
      group_invoice_run_invoices_path(group, invoice_run_id: invoice_run_id, returning: true)
    else
      group_invoices_path(group, returning: true)
    end
  end

  def invoice_run_invoice_path(invoice_run_id, invoice_id)
    invoice_run = InvoiceRun.find(invoice_run_id)
    if invoice_run.period_invoice_template
      group_period_invoice_template_invoice_run_invoice_path(
        group,
        invoice_run.period_invoice_template,
        invoice_run,
        id: invoice_id
      )
    else
      group_invoice_run_invoice_path(
        group, invoice_run_id: invoice_run_id, id: invoices.first.id
      )
    end
  end

  def sender
    params[:mail] == "true" && current_user
  end

  def invoices
    Invoice::Filter.new(params.merge(filter_params)).apply_or_none(group.issued_invoices)
  end

  def flash_message(action: action_name, count: nil, title: nil)
    I18n.t("#{controller_name}.#{action}", count: count, title: title)
  end

  def flash_message_create(count:, title:)
    action_name = (count < LIMIT_CREATE) ? :create : :create_batch
    flash_message(action: action_name, count: count, title: title)
  end

  def cancel_url
    session[:invoice_referer] || group_invoices_path(group)
  end

  # rubocop:todo Metrics/CyclomaticComplexity
  # rubocop:todo Metrics/MethodLength
  def assign_attributes # rubocop:disable Metrics/AbcSize
    entry.attributes = translated_text_params
    entry.creator = current_user
    entry.invoice = build_invoice
    entry.recipient_source = recipient_source

    if params[:invoice_items].present?
      entry.invoice.invoice_items = params[:invoice_items].map do |type|
        item = InvoiceItem.type_mappings[type.to_sym].new
        item.name = item.model_name.human
        item
      end
    end
  end
  # rubocop:enable Metrics/MethodLength
  # rubocop:enable Metrics/CyclomaticComplexity

  def assign_payment_information_from_config
    Globalized.languages.each do |locale|
      attr = :"payment_information_#{locale}"
      entry.send(:"#{attr}=", entry.invoice_config.send(attr))
    end
    entry.payment_information = entry.invoice_config.payment_information
  end

  def authorize_class
    authorize!(:index_issued_invoices, group)
  end

  def permitted_params
    # Used to permit dynamic_cost_parameters for invoice items that define them
    @permitted_params ||= super.tap do |permitted|
      next unless permitted.dig(:invoice, :invoice_items_attributes)

      permitted.dig(:invoice, :invoice_items_attributes).each do |index, attrs|
        parameters = params.dig(:invoice_run, :invoice, :invoice_items_attributes,
          index, :dynamic_cost_parameters)
        attrs[:dynamic_cost_parameters] = parameters&.to_unsafe_hash || {}
      end
    end
  end

  def globalized_permitted_attrs
    GlobalizedPermittedAttrs.new(model_class, permitted_attrs, invoice: Invoice).permitted_attrs
  end

  def cancel_all_invoices
    invoices.update_all(state: :cancelled, cancelled_at: Time.zone.today,
      updated_at: Time.zone.now).tap do
      InvoiceRun::ProcessedSubject
        .where(item_id: InvoiceItem.where(invoice: invoices.select(:id)))
        .delete_all
    end
  end

  def group = parent

  def build_invoice
    group.issued_invoices
      .build(model_params.present? ? permitted_params[:invoice] : {})
      .tap { |invoice| invoice.issued_at ||= Time.zone.today }
      .tap { |invoice| assign_default_prices_include_vat(invoice) }
      .tap { |invoice| assign_run_texts(invoice) }
  end

  # Keeps the mode of a submitted form, see VatInclusivePrices
  def assign_default_prices_include_vat(invoice)
    return if model_params.present? && permitted_params.dig(:invoice, :prices_include_vat).present?

    invoice.prices_include_vat = default_prices_include_vat
  end

  def prices_include_vat? = entry.invoice.prices_include_vat?

  def assign_run_texts(invoice)
    InvoiceRun.translated_attribute_names.each do |attr|
      invoice[attr] = entry.public_send(attr)
    end
  end

  def recipient_source
    InvoiceRuns::RecipientSourceBuilder.new(params, @group).recipient_source
  end

  def translated_text_params
    model_params&.permit(GlobalizedPermittedAttrs.new(
      InvoiceRun, InvoiceRun.translated_attribute_names
    ).permitted_attrs) || {}
  end

  def filter_params
    {
      from: params[:from] || "1.1.#{default_filter_year}",
      to: params[:to] || "31.12.#{default_filter_year}",
      ids: params[:ids] || []
    }
  end

  def default_filter_year
    entry&.created_at&.year || Time.zone.today.year
  end
end
