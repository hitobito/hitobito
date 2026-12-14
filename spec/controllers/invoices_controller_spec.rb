#  Copyright (c) 2017-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe InvoicesController do
  let(:group) { groups(:bottom_layer_one) }
  let(:person) { people(:bottom_member) }
  let(:invoice) { invoices(:invoice) }

  before { sign_in(person) }

  context "authorization" do
    it "may index when person has finance permission on layer group" do
      get :index, params: {group_id: group.id}
      expect(response).to be_successful
    end

    it "may edit when person has finance permission on layer group" do
      invoice = Invoice.create!(group: group, title: "test", recipient: person)
      get :edit, params: {group_id: group.id, id: invoice.id}
      expect(response).to be_successful
    end

    it "may not index when person has no finance permission on layer group" do
      expect do
        get :index, params: {group_id: groups(:top_layer).id}
      end.to raise_error(CanCan::AccessDenied)
    end

    it "may not edit when person has no finance permission on layer group" do
      invoice = Invoice.create!(group: groups(:top_layer), title: "test", recipient: person)
      expect do
        get :edit, params: {group_id: groups(:top_layer).id, id: invoice.id}
      end.to raise_error(CanCan::AccessDenied)
    end
  end

  context "GET#new" do
    it "GET#new supports creating invoice for without recipient params" do
      get :new, params: {group_id: group.id}
      expect(response).to be_successful
      expect(assigns(:invoice).recipient_id).to be_nil
      expect(assigns(:invoice).recipient_name).to be_nil
    end

    it "GET#new creating invoice for with Person recipient params" do
      get :new, params: {group_id: group.id, invoice: {recipient_type: "Person", recipient_id: person.id}}
      expect(response).to be_successful
      expect(assigns(:invoice).recipient).to be_present
      expect(assigns(:invoice).recipient_name).to be_present
    end

    it "GET#new prefills payment information in the language of the recipient" do
      group.invoice_config.update!(payment_information: "Zahlbar",
        payment_information_fr: "Payable")
      person.update!(language: :fr)

      get :new, params: {group_id: group.id,
                         invoice: {recipient_type: "Person", recipient_id: person.id}}

      expect(assigns(:invoice).payment_information).to eq "Payable"
    end

    it "GET#new creating invoice for with Group recipient params" do
      group = groups(:top_layer)
      sign_in(people(:top_leader))
      get :new, params: {group_id: group.id, invoice: {recipient_type: "Group", recipient_id: group.id}}
      expect(response).to be_successful
      expect(assigns(:invoice).recipient).to be_present
      expect(assigns(:invoice).recipient_name).to be_present
    end
  end

  context "GET#index" do
    it "preloads recipients" do
      invoices(:group_invoice).update!(group_id: group.id)

      get :index, params: {group_id: group.id}

      expect do
        assigns(:invoices).to_a
      end.to make.db_queries.with("Invoice Load" => 1, "Person Load" => 1, "Group Load" => 1)

      invoices = assigns(:invoices).to_a

      expect {
        invoices.each do |invoice|
          invoice.recipient.to_s
        end
      }.to make(0).db_queries # recipients are preloaded, so no additional queries
    end

    it "finds invoices by title" do
      update_issued_at_to_current_year

      get :index, params: {group_id: group.id, q: "Sent"}
      expect(assigns(:invoices)).to have(1).item
    end

    it "finds invoices by sequence_number" do
      get :index, params: {group_id: group.id, q: invoices(:invoice).sequence_number}
      expect(assigns(:invoices)).to have(1).item
    end

    it "finds invoices by recipient people.last_name" do
      update_issued_at_to_current_year

      get :index, params: {group_id: group.id, q: people(:top_leader).last_name}
      expect(assigns(:invoices)).to have(2).item
    end

    it "finds invoices by recipient people.first_name" do
      update_issued_at_to_current_year

      get :index, params: {group_id: group.id, q: people(:top_leader).first_name}
      expect(assigns(:invoices)).to have(2).item
    end

    it "finds invoices by recipient people.email" do
      update_issued_at_to_current_year

      get :index, params: {group_id: group.id, q: people(:top_leader).email}
      expect(assigns(:invoices)).to have(2).item
    end

    it "finds invoices by recipient people.company_name" do
      update_issued_at_to_current_year
      people(:top_leader).update!(company_name: "Hitobito Fanclub")

      get :index, params: {group_id: group.id, q: "hitobito"}
      expect(assigns(:invoices)).to have(2).item
    end

    it "finds nothing by owner.company_name" do
      update_issued_at_to_current_year
      creator = people(:bottom_member)
      creator.update!(company_name: "Greedy Ltd")
      Invoice.update_all(creator_id: creator.id)

      get :index, params: {group_id: group.id, q: creator.company_name}
      expect(assigns(:invoices)).to be_empty
    end

    it "finds nothing for dummy" do
      get :index, params: {group_id: group.id, q: "dummy"}
      expect(assigns(:invoices)).to be_empty
    end

    context "group invoices" do
      let(:group) { groups(:top_layer) }
      let(:person) { people(:top_leader) }

      it "GET#index finds invoices by recipient groups.name" do
        update_issued_at_to_current_year
        get :index, params: {group_id: group.id, q: groups(:top_group).name}
        expect(assigns(:invoices)).to have(1).item
      end

      it "GET#index finds invoices by recipient groups.email" do
        groups(:top_group).update!(email: "top_group@example.com")
        update_issued_at_to_current_year
        get :index, params: {group_id: group.id, q: groups(:top_group).email}
        expect(assigns(:invoices)).to have(1).item
      end
    end

    it "filters invoices by state" do
      get :index, params: {group_id: group.id, state: :draft}
      expect(assigns(:invoices)).to have(1).item
    end

    it "filters invoices by daterange" do
      invoice.update(issued_at: Time.zone.today)
      get :index, params: {group_id: group.id,
                           from: 1.year.ago.beginning_of_year,
                           to: 1.year.ago.end_of_year}
      expect(assigns(:invoices)).not_to include invoice
    end

    it "filters invoices by year with default set to current year" do
      invoice.update(issued_at: Time.zone.today)
      travel_to(1.year.ago) do
        get :index, params: {group_id: group.id}
      end
      expect(assigns(:invoices)).not_to include invoice
    end

    it "filters invoices by due_since" do
      invoice.update(due_at: 2.weeks.ago)
      get :index, params: {group_id: group.id, due_since: :one_week}
      expect(assigns(:invoices)).to have(1).item
    end

    context "invoice type filter" do
      let(:plain_run) { Fabricate(:invoice_run) }

      let!(:from_plain_run_invoice) do
        Fabricate(:invoice, group: invoice.group, invoice_run: plain_run)
      end

      it "shows invoices of every type by default" do
        get :index, params: {group_id: group.id}
        expect(assigns(:invoices)).to include(invoice, from_plain_run_invoice)
      end

      it "excludes invoices from runs when from_standalone_invoice_run is deselected" do
        get :index, params: {group_id: group.id, from_standalone_invoice_run: "0"}
        expect(assigns(:invoices)).to include invoice
        expect(assigns(:invoices)).not_to include from_plain_run_invoice
      end

      it "excludes standalone invoices when standalone is deselected" do
        get :index, params: {group_id: group.id, standalone: "0"}
        expect(assigns(:invoices)).not_to include invoice
        expect(assigns(:invoices)).to include from_plain_run_invoice
      end
    end

    it "ignores page param when passing in ids" do
      update_issued_at_to_current_year
      get :index, params: {group_id: group.id, ids: Invoice.pluck(:id).join(","), page: 2}
      expect(assigns(:invoices)).to have(2).items
    end

    it "exports pdf in background ordered by sequence number asc" do
      update_issued_at_to_current_year

      expected_ids = [invoice.id, invoices(:sent).id]
      expect(Export::InvoicesJob).to receive(:new).with(anything, anything, expected_ids, anything).and_call_original

      expect do
        get :index, params: {
          group_id: group.id,
          sort: :sequence_number,
          sort_dir: :asc
        }, format: :pdf
      end.to change { Delayed::Job.count }.by(1)
    end

    it "exports pdf in background ordered by sequence number desc" do
      update_issued_at_to_current_year

      expected_ids = [invoices(:sent).id, invoice.id]
      expect(Export::InvoicesJob).to receive(:new).with(:pdf, anything, expected_ids, anything).and_call_original

      expect do
        get :index, params: {
          group_id: group.id,
          sort: :sequence_number,
          sort_dir: :desc
        }, format: :pdf
      end.to change { Delayed::Job.count }.by(1)
    end

    it "exports labels pdf" do
      get :index, params: {group_id: group.id, label_format_id: label_formats(:standard).id}, format: :pdf
      expect(response.media_type).to eq("application/pdf")
    end

    describe "tabular exports" do
      let(:expected_ids) { [invoice.id, invoices(:sent).id] }
      let(:now) { Time.zone.now }
      let(:options) { {filename: "rechnungen"} }

      before do
        update_issued_at_to_current_year
        freeze_time
      end

      it "exports csv" do
        expect(Export::InvoicesJob).to receive(:new).with(:csv, anything, expected_ids, options).and_call_original

        expect do
          get :index, params: {group_id: group.id}, format: :csv
        end.to change { Delayed::Job.count }.by(1)
      end
      it "exports xlsx" do
        expect(Export::InvoicesJob).to receive(:new).with(:xlsx, anything, expected_ids, options).and_call_original

        expect do
          get :index, params: {group_id: group.id}, format: :xlsx
        end.to change { Delayed::Job.count }.by(1)
      end

      it "exports the invoice items as csv" do
        expect(Export::InvoiceItemsJob).to receive(:new)
          .with(:csv, anything, expected_ids, {filename: "rechnungsposten"}).and_call_original

        expect do
          get :index, params: {group_id: group.id, invoice_items: true}, format: :csv
        end.to change { Delayed::Job.count }.by(1)
      end

      it "exports the invoice items as xlsx" do
        expect(Export::InvoiceItemsJob).to receive(:new)
          .with(:xlsx, anything, expected_ids, {filename: "rechnungsposten"}).and_call_original

        expect do
          get :index, params: {group_id: group.id, invoice_items: true}, format: :xlsx
        end.to change { Delayed::Job.count }.by(1)
      end
    end

    it "handles exporting only one invoice" do
      expected_ids = [invoice.id]
      expected_options = {filename: /^Rechnung[-].*/i}

      expect(Export::InvoicesJob).to receive(:new)
        .with(:csv, anything, expected_ids, expected_options).and_call_original

      expect do
        get :index, params: {group_id: group.id, state: :draft}, format: :csv
      end.to change { Delayed::Job.count }.by(1)
    end

    it "handles exporting no invoices" do
      expected_options = {filename: "rechnungen"}

      expect(Export::InvoicesJob).to receive(:new)
        .with(:csv, anything, [], expected_options).and_call_original

      expect do
        get :index, params: {group_id: group.id, q: "dummy"}, format: :csv
      end.to change { Delayed::Job.count }.by(1)
    end

    it "renders json" do
      update_issued_at_to_current_year
      get :index, params: {group_id: group.id}, format: :json
      json = JSON.parse(response.body).deep_symbolize_keys
      expect(json[:current_page]).to eq 1
      expect(json[:total_pages]).to eq 1
      expect(json[:next_page_link]).to be_nil
      expect(json[:prev_page_link]).to be_nil
      expect(json[:invoices]).to have(2).items

      expect(json[:invoices].first[:links][:invoice_items]).to have(2).items
      expect(json[:invoices].last[:links][:invoice_items]).to have(1).items

      expect(json[:linked][:groups]).to have(1).item
      expect(json[:linked][:groups].first[:id].to_i).to eq groups(:bottom_layer_one).id

      expect(json[:linked][:invoice_items]).to have(3).items

      expect(json[:links][:"invoices.creator"][:href]).to eq "http://test.host/de/people/{invoices.creator}.json"
      expect(json[:links][:"invoices.recipient"][:href]).to eq "http://test.host/de/people/{invoices.recipient}.json"
    end

    context "rendering view" do
      render_views
      let(:dom) { Capybara::Node::Simple.new(response.body) }
      let(:current_year) { Time.zone.now.year }

      it "renders invoice with title" do
        invoice.update(title: "Testrechnung")
        get :index, params: {group_id: group.id}
        expect(dom).to have_link "Testrechnung", href: group_invoice_path(group_id: group.id, id: invoice.id)
      end

      it "renders filter with default date values" do
        get :index, params: {group_id: group.id}
        expect(dom).to have_field("from", with: "1.1.#{current_year}")
        expect(dom).to have_field("to", with: "31.12.#{current_year}")
      end

      it "renders checked invoice type checkboxes without template type when templates are disabled" do
        get :index, params: {group_id: group.id}
        expect(dom).to have_field("Einzelrechnungen", checked: true)
        expect(dom).to have_field("from_standalone_invoice_run", checked: true)
        expect(dom).not_to have_field("from_template_invoice_run")
      end

      context "with period invoice templates enabled" do
        around do |example|
          original = Settings.groups.period_invoice_templates.enabled
          Settings.groups.period_invoice_templates.enabled = true
          Rails.application.reload_routes!
          example.run
          Settings.groups.period_invoice_templates.enabled = original
          Rails.application.reload_routes!
        end

        it "renders checked checkboxes for all invoice types" do
          get :index, params: {group_id: group.id}
          Invoice::TYPE_SCOPES.each do |type|
            expect(dom).to have_field(type.to_s, checked: true)
          end
        end
      end
    end
  end

  context "GET#show" do
    it "GET#show assigns payment if invoice has been sent" do
      invoice.update(state: :sent)
      get :show, params: {group_id: group.id, id: invoice.id}
      expect(assigns(:payment)).to be_present
      expect(assigns(:payment_valid)).to eq true
      expect(assigns(:payment).amount.to_f).to eq 5.35
    end

    it "GET#show assigns payment with amount_open" do
      invoice.update(state: :sent)
      invoice.payments.create!(amount: 0.5)
      get :show, params: {group_id: group.id, id: invoice.id}
      expect(assigns(:payment)).to be_present
      expect(assigns(:payment_valid)).to eq true
      expect(assigns(:payment).amount.to_f).to eq 4.85
    end

    it "GET#show assigns payment with flash parameters" do
      invoice.update(state: :sent)
      allow(subject).to receive(:flash).and_return(payment: {})
      get :show, params: {group_id: group.id, id: invoice.id}
      expect(assigns(:payment)).to be_present
      expect(assigns(:payment_valid)).to eq false
    end

    it "exports pdf" do
      expect do
        get :show, params: {group_id: group.id, id: invoice.id}, format: :pdf
      end.to change { Delayed::Job.count }.by(1)
    end

    it "exports pdf without payment_slip when payment_slip: false" do
      expect(Export::InvoicesJob).to receive(:new).with(:pdf, person.id, [invoice.id],
        hash_including(payment_slip: false)).and_call_original
      get :show, params: {group_id: group.id, id: invoice.id, payment_slip: false}, format: :pdf
    end

    it "exports pdf without articles when articles: false" do
      expect(Export::InvoicesJob).to receive(:new).with(:pdf, person.id, [invoice.id],
        hash_including(articles: false)).and_call_original
      get :show, params: {group_id: group.id, id: invoice.id, articles: false}, format: :pdf
    end

    it "exports pdf without reminders when reminders: false" do
      expect(Export::InvoicesJob).to receive(:new).with(:pdf, person.id, [invoice.id],
        hash_including(reminders: false)).and_call_original
      get :show, params: {group_id: group.id, id: invoice.id, reminders: false}, format: :pdf
    end

    describe "rendering view" do
      render_views
      let(:dom) { Capybara::Node::Simple.new(response.body) }

      %w[ch_es ch_bes].each do |payment_slip|
        it "shows the account number for an invoice with payment slip #{payment_slip}" do
          invoice.update_columns(payment_slip:)
          get :show, params: {group_id: group.id, id: invoice.id}
          expect(dom).to have_content invoice.account_number
        end
      end

      %w[ch_esr ch_besr qr no_ps].each do |payment_slip|
        it "does not show the account number for an invoice with payment slip #{payment_slip}" do
          invoice.update_columns(payment_slip:)
          get :show, params: {group_id: group.id, id: invoice.id}
          expect(dom).not_to have_content invoice.account_number
        end
      end
    end

    describe "tabular exports" do
      let(:now) { Time.zone.now }
      let(:options) { {filename: invoice.filename("").to_s} }

      before { freeze_time }

      it "exports csv" do
        expect(Export::InvoicesJob).to receive(:new).with(:csv, anything, [invoice.id], options).and_call_original

        expect do
          get :show, params: {group_id: group.id, id: invoice.id}, format: :csv
        end.to change { Delayed::Job.count }.by(1)
      end

      it "exports xslx" do
        expect(Export::InvoicesJob).to receive(:new).with(:xlsx, anything, [invoice.id], options).and_call_original

        expect do
          get :show, params: {group_id: group.id, id: invoice.id}, format: :xlsx
        end.to change { Delayed::Job.count }.by(1)
      end
    end

    it "renders json" do
      get :show, params: {group_id: group.id, id: invoice.id}, format: :json
      json = JSON.parse(response.body).deep_symbolize_keys
      expect(json[:invoices]).to have(1).items
      expect(json[:invoices].first[:total]).to eq "5.35"
      expect(json[:invoices].first[:links][:invoice_items]).to have(2).items

      expect(json[:linked][:groups]).to have(1).item
      expect(json[:linked][:groups].first[:id].to_i).to eq groups(:bottom_layer_one).id

      expect(json[:linked][:invoice_items]).to have(2).items

      expect(json[:links][:"invoices.creator"][:href]).to eq "http://test.host/de/people/{invoices.creator}.json"
      expect(json[:links][:"invoices.recipient"][:href]).to eq "http://test.host/de/people/{invoices.recipient}.json"
    end
  end

  context "DELETE#destroy" do
    it "moves invoice to cancelled state" do
      expect do
        delete :destroy, params: {group_id: group.id, id: invoice.id}
      end.not_to change { group.issued_invoices.count }
      expect(invoice.reload.state).to eq "cancelled"
      expect(response).to redirect_to group_invoice_path(group, invoice)
      expect(flash[:notice]).to eq "Rechnung wurde storniert."
      expect(invoice.cancelled_at).to eq Time.zone.today
    end
  end

  context "POST#create" do
    it "POST#create sets creator_id to current_user" do
      expect do
        post :create, params: {group_id: group.id, invoice: {
          title: "current_user",
          recipient_type: "Person",
          recipient_id: person.id
        }}
      end.to change { Invoice.count }.by(1)

      expect(Invoice.find_by(title: "current_user").creator).to eq(person)
    end

    it "POST#create allows to manually adjust the recipient address" do
      expect do
        post :create,
          params: {group_id: group.id,
                   invoice: {
                     title: "current_user",
                     recipient_type: "Person",
                     recipient_id: person.id,
                     recipient_first_name: "Tim",
                     recipient_last_name: "Testermann",
                     recipient_street: "Alphastrasse", recipient_housenumber: "1", recipient_zip_code: "8000",
                     recipient_town: "Zürich"
                   }}
      end.to change { Invoice.count }.by(1)

      expect(Invoice.find_by(title: "current_user").recipient_address_values).to eq [
        "Tim Testermann", "Alphastrasse 1", "8000 Zürich"
      ]
    end

    it "POST#create allows to manually adjust the recipient email" do
      expect do
        post :create,
          params: {group_id: group.id,
                   invoice: {
                     title: "current_user",
                     recipient_type: "Person",
                     recipient_id: person.id,
                     recipient_email: "test@unit.com"
                   }}
      end.to change { Invoice.count }.by(1)

      expect(Invoice.find_by(title: "current_user").recipient_email).to eq("test@unit.com")
    end

    it "POST#create accepts nested attributes for invoice_items" do
      expect do
        post :create, params: {
          group_id: group.id,
          invoice: {
            title: "current_user",
            recipient_type: "Person",
            recipient_id: person.id,
            invoice_items_attributes: {
              "1": {
                name: "pen",
                description: "simple pen",
                cost_center: "board",
                account: "advertisment",
                vat_rate: 0.0,
                unit_cost: 22.0,
                count: 1,
                _destroy: false
              }
            }
          }
        }
      end.to change { Invoice.count }.by(1)
      expect(assigns(:invoice).invoice_items).to have(1).entry
      expect(assigns(:invoice).invoice_items.first.cost_center).to eq "board"
      expect(assigns(:invoice).invoice_items.first.account).to eq "advertisment"
    end
  end

  context "with prices including vat" do
    render_views

    let(:dom) { Capybara::Node::Simple.new(response.body) }

    before do
      allow(Settings.invoices.prices_include_vat).to receive(:enabled).and_return(true)
      group.invoice_config.update_columns(prices_include_vat: true)
    end

    it "GET#edit shows unit cost of invoice items including vat" do
      get :edit, params: {group_id: group.id, id: invoice.id}

      expect(dom).to have_css "input[name$='[unit_cost]'][value='1.62']"
      expect(dom).to have_css "input[placeholder='Preis inkl. MWSt.']"
    end

    it "POST#create stores unit cost of invoice items without vat" do
      post :create, params: {group_id: group.id, invoice: {
        title: "vat", recipient_type: "Person", recipient_id: person.id,
        invoice_items_attributes: {"1" => {name: "pen", unit_cost: "10.81", vat_rate: "8.1", count: "2"}}
      }}

      item = Invoice.find_by(title: "vat").invoice_items.first
      expect(item.unit_cost).to eq 10.0
      expect(item.cost).to eq 20.0
    end
  end

  it "POST#create allows to set translated invoice item names" do
    expect do
      post :create, params: {group_id: group.id, invoice: {
        title: "current_user",
        recipient_type: "Person",
        recipient_id: person.id,
        invoice_items_attributes: {
          "1": {
            name: "Stift",
            name_fr: "Crayon",
            cost_center: "board",
            account: "advertisment",
            vat_rate: 0.0,
            unit_cost: 22.0,
            count: 1,
            _destroy: false
          }
        }
      }}
    end.to change { Invoice.count }.by(1)

    expect(Invoice.find_by(title: "current_user").invoice_items.first.name).to eq("Stift")
    expect(Invoice.find_by(title: "current_user").invoice_items.first.name_fr).to eq("Crayon")
  end

  context "with dynamic invoice item" do
    render_views

    let(:dom) { Capybara::Node::Simple.new(response.body) }
    let(:invoice) do
      Fabricate(:invoice, group: group, recipient: people(:bottom_member))
    end
    let!(:item) do
      Invoice::RoleCountItem.new(
        invoice: invoice,
        name: "Mitgliederbeitrag",
        dynamic_cost_parameters: {
          role_types: [Group::BottomLayer::Member.sti_name],
          unit_cost: 10.50,
          period_start_on: 1.month.ago.to_date,
          period_end_on: 1.month.from_now.to_date
        }
      ).tap(&:recalculate!)
    end

    def item_field_prefix
      id_field = dom.find("input[name$='[id]'][value='#{item.id}']", visible: false)
      id_field[:name].delete_suffix("[id]")
    end

    it "GET#edit does not render unit_cost or count fields for dynamic items" do
      get :edit, params: {group_id: group.id, id: invoice.id}

      prefix = item_field_prefix
      expect(dom).to have_css("input[name='#{prefix}[type]']", visible: false)
      expect(dom).not_to have_css("input[name='#{prefix}[unit_cost]']", visible: false)
      expect(dom).not_to have_css("input[name='#{prefix}[count]']", visible: false)
    end

    it "PATCH#update with the values of the edit form keeps count and total of dynamic items" do
      # count as stored when the invoice was issued, differs from a fresh calculation
      item.update_columns(count: 5)
      invoice.reload.recalculate!
      expect(invoice.reload.total).to eq 52.50

      get :edit, params: {group_id: group.id, id: invoice.id}
      prefix = item_field_prefix
      # submit the item fields exactly as rendered by the edit form
      item_attrs = dom.all("input[name^='#{prefix}[']", visible: false)
        .to_h { |input| [input[:name].delete_prefix("#{prefix}[").delete_suffix("]"), input[:value]] }
        .reject { |key, _| key.include?("[") || key.include?("]") }

      patch :update, params: {group_id: group.id, id: invoice.id, invoice: {
        title: "Geänderter Titel",
        invoice_items_attributes: {"0" => item_attrs}
      }}

      invoice.reload
      expect(invoice.title).to eq "Geänderter Titel"
      expect(invoice.invoice_items.first.count).to eq 5
      expect(invoice.total).to eq 52.50
    end
  end

  def update_issued_at_to_current_year
    sent = invoices(:sent)
    if sent.issued_at.year != Time.zone.today.year
      sent.update(issued_at: Time.zone.today.beginning_of_year)
    end
  end
end
