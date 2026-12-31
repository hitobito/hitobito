# frozen_string_literal: true

require "spec_helper"

#  Copyright (c) 2017-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

describe InvoiceRunsController do
  let(:list) { mailing_lists(:leaders) }

  context "authorization" do
    let(:group) { groups(:bottom_layer_one) }
    let(:person) { people(:bottom_member) }

    before { sign_in(person) }

    it "may new when person has finance permission on layer group" do
      get :new, params: {group_id: group.id, ids: person.id}
      expect(response).to be_successful
      expect(assigns(:invoice_run)).to have(1).recipient(person)
    end

    it "may update when person has finance permission on layer group" do
      put :update, params: {group_id: group.id}
      expect(response).to redirect_to group_invoices_path(group, returning: true)
    end

    it "may not index when person has no finance permission on layer group" do
      expect do
        get :new, params: {group_id: groups(:top_layer).id}
      end.to raise_error(CanCan::AccessDenied)
    end

    it "may not edit when person has finance permission on layer group" do
      expect do
        put :update, params: {group_id: groups(:top_layer).id}
      end.to raise_error(CanCan::AccessDenied)
    end
  end

  context "index" do
    let(:group) { groups(:top_layer) }
    let(:person) { people(:top_leader) }
    render_views
    let(:node) { Capybara::Node::Simple.new(response.body) }

    before { sign_in(person) }

    context "recipient count column" do
      let(:column) { node.find("#main table tbody tr td:eq(3)") }

      it "renders final Empfänger count" do
        InvoiceRun.create!(group: group, title: "title", recipients_processed: 20, recipients_total: 20,
          recipient_source: PeopleFilter.new)
        get :index, params: {group_id: group.id}
        expect(column).to have_text("20")
      end
    end

    it "renders only standalone invoice lists if used outside of a period invoice template" do
      period_invoice_template = Fabricate(:period_invoice_template)
      InvoiceRun.create!(group: group, title: "dependent", recipients_processed: 20, recipients_total: 20,
        recipient_source: PeopleFilter.new, period_invoice_template:)
      InvoiceRun.create!(group: group, title: "standalone", recipients_processed: 20, recipients_total: 20,
        recipient_source: PeopleFilter.new)
      get :index, params: {group_id: group.id}
      expect(node).to have_text("standalone")
      expect(node).not_to have_text("dependent")
    end
  end

  context "parameter handling" do
    let(:group) { groups(:top_layer) }
    let(:person) { people(:top_leader) }

    before { sign_in(person) }

    it "values from ids is built into people filter" do
      get :new,
        params: {
          group_id: group.id,
          ids: "#{person.id},#{people(:bottom_member).id}"
        }

      expect(response).to be_successful
      expect(assigns(:invoice_run)).to have(2).recipients(person)
    end

    it "values from filter param" do
      leader = Fabricate(Group::TopLayer::TopAdmin.sti_name, group: group).person
      role_types = [Group::TopLayer::TopAdmin]

      get :new,
        params: {
          group_id: group.id,
          filter: {
            group_id: group.id,
            range: "deep",
            filters: {
              role: {role_type_ids: role_types.collect(&:type_id).join("-")}
            }
          }
        }

      expect(response).to be_successful
      expect(assigns(:invoice_run)).to have(1).recipients(person)
      expect(assigns(:invoice_run).recipients(person)).to eq([leader])
    end

    it "handles blank filter params" do
      Fabricate(Group::TopLayer::TopAdmin.sti_name, group: group)

      get :new,
        params: {
          group_id: group.id,
          ids: people(:bottom_member).id,
          filter: {
            group_id: group.id,
            range: "",
            filters: ""
          }
        }

      expect(response).to be_successful
      expect(assigns(:invoice_run)).to have(1).recipients(person)
    end

    context "with invalid params" do
      render_views

      let(:form) do
        Capybara::Node::Simple.new(response.body).find("form[action='#{group_invoice_run_path(group)}']")
      end

      it "keeps filter params as hash in rerendered form" do
        post :create, params: {
          group_id: group.id,
          invoice_run: {title: ""},
          filter: {group_id: group.id, range: "deep", filters: {role: {role_type_ids: "1-2"}}}
        }

        expect(response).to have_http_status(:unprocessable_content)
        expect(form).to have_field("filter[group_id]", type: :hidden, with: group.id.to_s)
        expect(form).to have_field("filter[range]", type: :hidden, with: "deep")
        expect(form).to have_field("filter[filters][role][role_type_ids]", type: :hidden, with: "1-2")
      end
    end
  end

  context "sheet title" do
    let(:group) { groups(:top_layer) }
    let(:person) { people(:top_leader) }

    before { sign_in(person) }

    let(:sheet_title) { Capybara::Node::Simple.new(response.body).find(".content-header") }

    render_views

    it "renders Rechnungslauf title for single person" do
      get :new,
        params: {
          group_id: group.id,
          ids: person.id.to_s
        }

      expect(sheet_title).to have_text "Rechnungslauf"
    end

    it "renders Rechnungslauf title for multiple people" do
      get :new,
        params: {
          group_id: group.id,
          ids: "#{person.id},#{people(:top_leader).id}"
        }

      expect(sheet_title).to have_text "Rechnungslauf"
    end

    it "renders Rechnungslauf title for abo" do
      get :new,
        params: {
          group_id: group.id,
          invoice_run: {recipient_source_id: list.id, recipient_source_type: list.class}
        }

      expect(sheet_title).to have_text "Rechnungslauf"
    end
  end

  context "authorized" do
    let(:group) { groups(:top_layer) }
    let(:person) { people(:top_leader) }

    before do
      travel_to(Time.zone.now.change(month: 6))
      sign_in(person)
    end

    it "GET#new assigns_attributes and renders crud/new template" do
      get :new, params: {group_id: group.id, ids: person.id}
      expect(response).to render_template("crud/new")
      expect(assigns(:invoice_run).recipients(person)).to eq [person]
    end

    it "GET#new assigns invoice_run from recipient_source" do
      get :new,
        params: {group_id: group.id, invoice_run: {recipient_source_id: list.id, recipient_source_type: list.class}}
      expect(response).to render_template("crud/new")
      expect(assigns(:invoice_run).recipient_source).to eq list
    end

    it "GET#new assigns payment_information from invoice_config" do
      group.invoice_config.update(payment_information: "Bitte schnellstmöglich einzahlen",
        payment_information_fr: "Veuillez payer au plus vite")

      get :new,
        params: {group_id: group.id, invoice_run: {recipient_source_id: list.id, recipient_source_type: list.class}}
      expect(response).to render_template("crud/new")
      expect(assigns(:invoice_run).payment_information).to eq "Bitte schnellstmöglich einzahlen"
      expect(assigns(:invoice_run).payment_information_de).to eq "Bitte schnellstmöglich einzahlen"
      expect(assigns(:invoice_run).payment_information_fr).to eq "Veuillez payer au plus vite"
      expect(assigns(:invoice_run).payment_information_en).to be_nil
    end

    it "GET#new assigns fallback payment_information for language of the user" do
      group.invoice_config.update(payment_information: "Bitte schnellstmöglich einzahlen")

      get :new, params: {locale: "en", group_id: group.id,
                         invoice_run: {recipient_source_id: list.id, recipient_source_type: list.class}}

      expect(assigns(:invoice_run).payment_information).to eq "Bitte schnellstmöglich einzahlen"
      expect(assigns(:invoice_run).payment_information_de).to eq "Bitte schnellstmöglich einzahlen"
      expect(assigns(:invoice_run).payment_information_en).to eq "Bitte schnellstmöglich einzahlen"
      expect(assigns(:invoice_run).payment_information_fr).to be_nil
    end

    it "POST#create creates an invoice for single member" do
      expect do
        post :create, params: {group_id: group.id, ids: person.id, invoice_run:
          {title: "Title", invoice: invoice_attrs}}
      end.to change { group.issued_invoices.count }.by(1)

      expect(response).to redirect_to group_invoice_run_invoices_path(group, InvoiceRun.last, returning: true)
      expect(flash[:notice]).to include "Rechnung <i>Title</i> wurde erstellt."
    end

    it "POST#create does not create invoices if invoice item has no count" do
      attrs = invoice_attrs.deep_merge(invoice_items_attributes: {"1" => {count: ""}})
      expect do
        post :create, params: {group_id: group.id, ids: person.id, invoice_run:
          {title: "Title", invoice: attrs}}
      end.not_to change { group.issued_invoices.count }

      expect(response).to have_http_status(:unprocessable_content)
      expect(assigns(:invoice_run).errors.full_messages).to eq ["Anzahl muss ausgefüllt werden"]
    end

    it "POST#create sets creator_id to current_user" do
      expect do
        post :create,
          params: {group_id: group.id,
                   ids: person.id,
                   invoice_run: {title: "current_user", invoice: invoice_attrs}}
      end.to change { group.issued_invoices.count }.by(1)

      expect(Invoice.find_by(title: "current_user").creator).to eq(person)
    end

    it "POST#create allows to set translated title" do
      expect do
        post :create,
          params: {group_id: group.id,
                   ids: person.id,
                   invoice_run: {title: "current_user", title_fr: "personne",
                                 invoice: invoice_attrs}}
      end.to change { group.issued_invoices.count }.by(1)

      created = InvoiceRun.last
      expect(created.title).to eq "current_user"
      expect(created.title_fr).to eq "personne"
      expect(Invoice.find_by(title: "current_user").creator).to eq(person)
    end

    it "POST#create allows to set translated description and payment information" do
      post :create, params: {group_id: group.id, ids: person.id, invoice_run: {
        title: "Title",
        description: "Beschreibung", description_fr: "Déscription",
        payment_information: "Zahlbar", payment_information_fr: "Payable",
        invoice: invoice_attrs
      }}

      run = InvoiceRun.last
      expect(run.description_fr).to eq "Déscription"
      expect(run.payment_information_fr).to eq "Payable"
      expect(run.invoices.first.description).to eq "Beschreibung"
      expect(run.invoices.first.payment_information).to eq "Zahlbar"
    end

    it "POST#create allows to set translated invoice item names" do
      post :create, params: {group_id: group.id, ids: person.id, invoice_run: {
        title: "Title",
        invoice: {
          invoice_items_attributes: {
            "1" => {name: "Stift", name_fr: "Crayon", unit_cost: 1, count: 1}
          }
        }
      }}

      item = InvoiceRun.last.invoices.first.invoice_items.first
      expect(item.name).to eq "Stift"
      expect(item.name_fr).to eq "Crayon"
    end

    it "POST#create for mailing list recipient_source redirects to invoice_runs page" do
      Subscription.create!(mailing_list: list, subscriber: groups(:top_group), role_types: [Group::TopGroup::Leader])
      expect do
        post :create,
          params: {group_id: group.id,
                   invoice_run: {recipient_source_id: list.id, recipient_source_type: list.class,
                                 title: "test", invoice: invoice_attrs}}
      end.to change { group.issued_invoices.count }.by(1)
      expect(assigns(:invoice_run).recipient_source).to eq list
      expect(response).to redirect_to group_invoice_runs_path(group)
    end

    it "POST#create for people filter recipient_source redirects to invoice_runs page" do
      expect do
        post :create,
          params: {group_id: group.id,
                   invoice_run: {title: "test", invoice: invoice_attrs},
                   filter: {
                     group_id: group.id,
                     range: "layer",
                     filters: {}
                   }}
      end.to change { group.issued_invoices.count }.by(1)
      expect(assigns(:invoice_run).recipient_source_type).to eq PeopleFilter.sti_name
      expect(response).to redirect_to group_invoice_run_invoices_path(group, assigns(:invoice_run), returning: true)
    end

    it "POST#create an invoice in background" do
      stub_const("InvoiceRunsController::LIMIT_CREATE", 2)
      Subscription.create!(mailing_list: list, subscriber: groups(:top_group), role_types: [Group::TopGroup::Leader])
      Subscription.create!(mailing_list: list, subscriber: groups(:bottom_layer_one),
        role_types: [Group::BottomLayer::Member])
      expect do
        post :create,
          params: {group_id: group.id,
                   invoice_run: {recipient_source_id: list.id, recipient_source_type: list.class,
                                 title: "test", invoice: invoice_attrs}}
        Delayed::Job.last.payload_object.perform
      end.to change { group.issued_invoices.count }.by(2)

      expect(flash[:notice]).to include "Rechnung <i>test</i> wird für 2 Empfänger im Hintergrund erstellt."
      expect(response).to redirect_to group_invoice_runs_path(group)
    end

    it "PUT#update informs if no invoice has been selected" do
      post :update, params: {group_id: group.id, from: 1.year.from_now, to: 2.years.from_now}
      expect(response).to redirect_to group_invoices_path(group, returning: true)
      expect(flash[:alert]).to include "Es muss mindestens eine Rechnung ausgewählt werden."
    end

    it "PUT#update does not touch any invoice when ids param is blank, even though other " \
      "invoices exist in the default filter range" do
      invoice = Invoice.create!(group: group, title: "test", recipient: person,
        invoice_items_attributes:
          {"1" => {name: "item1", unit_cost: 1, count: 1}})
      expect do
        post :update, params: {group_id: group.id}
      end.not_to change { invoice.reload.state }
      expect(response).to redirect_to group_invoices_path(group, returning: true)
      expect(flash[:alert]).to include "Es muss mindestens eine Rechnung ausgewählt werden."
      expect(invoice.reload.state).to eq "draft"
    end

    it "PUT#update moves invoice to sent state" do
      invoice = Invoice.create!(group: group, title: "test", recipient: person,
        invoice_items_attributes:
          {"1" => {name: "item1", unit_cost: 1, count: 1}})
      travel(1.day) do
        expect do
          expect do
            post :update, params: {group_id: group.id, ids: invoice.id}
          end.to change { invoice.reload.updated_at }
        end.not_to change { Delayed::Job.count }
      end
      expect(response).to redirect_to group_invoices_path(group, returning: true)
      expect(flash[:notice][0]).to match(/Rechnung \d+-\d+ wurde gestellt./)
      expect(invoice.reload.state).to eq "issued"
      expect(invoice.due_at).to be_present
      expect(invoice.issued_at).to be_present
    end

    it "PUT#update redirects to invoice_run_invoices path if invoice_run is set" do
      invoice_run = InvoiceRun.create!(title: :title, group: group, recipient_source: PeopleFilter.new)
      invoice = Invoice.create!(group: group, title: "test", recipient: person,
        invoice_run: invoice_run,
        invoice_items_attributes:
          {"1" => {name: "item1", unit_cost: 1, count: 1}})
      post :update, params: {group_id: group.id, invoice_run_id: invoice_run.id, ids: invoice.id}
      expect(response).to redirect_to group_invoice_run_invoices_path(group, invoice_run, returning: true)
    end

    it "PUT#update redirects to invoice_run_invoice path if invoice_run is set and singular is true" do
      invoice_run = InvoiceRun.create!(title: :title, group: group, recipient_source: PeopleFilter.new)
      invoice = Invoice.create!(group: group, title: "test", recipient: person,
        invoice_run: invoice_run,
        invoice_items_attributes:
          {"1" => {name: "item1", unit_cost: 1, count: 1}})
      post :update, params: {group_id: group.id, invoice_run_id: invoice_run.id, ids: invoice.id, singular: true}
      expect(response).to redirect_to group_invoice_run_invoice_path(group, invoice_run, invoice)
    end

    # NOTE: that dance seems odd, should we not just globally activate that feature for tests?
    context "with period invoice template" do
      around do |example|
        original = Settings.groups.period_invoice_templates.enabled
        Settings.groups.period_invoice_templates.enabled = true
        Rails.application.reload_routes!
        example.run
        Settings.groups.period_invoice_templates.enabled = original
        Rails.application.reload_routes!
      end

      it "PUT#update redirects to period template nested path if invoice_run is set and singular is true" do
        period_invoice_template = Fabricate(:period_invoice_template)
        invoice_run = InvoiceRun.create!(title: :title, group: group, recipient_source: PeopleFilter.new,
          period_invoice_template:)
        invoice = Invoice.create!(group: group, title: "test", recipient: person,
          invoice_run: invoice_run,
          invoice_items_attributes:
          {"1" => {name: "item1", unit_cost: 1, count: 1}})
        post :update, params: {group_id: group.id, invoice_run_id: invoice_run.id, ids: invoice.id, singular: true}
        expect(response).to redirect_to group_period_invoice_template_invoice_run_invoice_path(group,
          period_invoice_template, invoice_run, invoice)
      end
    end

    it "PUT#update can move multiple invoices at once" do
      invoice = Invoice.create!(group: group, title: "test", recipient: person,
        invoice_items_attributes:
          {"1" => {name: "item1", unit_cost: 1, count: 1}})

      other = Invoice.create!(group: group, title: "test", recipient: person,
        invoice_items_attributes:
          {"1" => {name: "item1", unit_cost: 1, count: 1}})
      travel(1.day) do
        expect do
          post :update, params: {group_id: group.id, ids: [invoice.id, other.id].join(",")}
        end.to change { other.reload.updated_at }
      end
      expect(response).to redirect_to group_invoices_path(group, returning: true)
      expect(flash[:notice]).to include "2 Rechnungen wurden gestellt."
    end

    it "PUT#update enqueues job" do
      invoice = Invoice.create!(group: group, title: "test", recipient: person,
        invoice_items_attributes:
          {"1" => {name: "item1", unit_cost: 1, count: 1}})

      expect do
        post :update, params: {group_id: group.id, ids: [invoice.id].join(","), mail: "true"}
      end.to change { Delayed::Job.count }.by(1)

      expect(response).to redirect_to group_invoices_path(group, returning: true)
      expect(flash[:notice][0]).to match(/Rechnung \d+-\d+ wurde gestellt./)
      expect(flash[:notice][1]).to match(/Rechnung \d+-\d+ wird im Hintergrund per E-Mail verschickt./)
    end

    it "PUT#update uses year of invoice_run created_at as default filter_param from and to" do
      invoice_run = InvoiceRun.create!(title: :title, group: group, recipient_source: PeopleFilter.new,
        created_at: 10.years.ago)
      invoice = Invoice.create!(group: group, title: "test", recipient: person, invoice_run: invoice_run)

      expect(Invoice::Filter).to receive(:new).with(hash_including(from: "1.1.#{10.years.ago.year}",
        to: "31.12.#{10.years.ago.year}")).and_call_original
      post :update, params: {group_id: group.id, invoice_run_id: invoice_run.id, ids: invoice.id}
    end

    describe "DELETE#destroy" do
      it "informs if no invoice has been selected" do
        delete :destroy, params: {group_id: group.id, from: 1.year.from_now, to: 2.years.from_now}
        expect(response).to redirect_to group_invoices_path(group, returning: true)
        expect(flash[:alert]).to include "Zuerst muss eine Rechnung ausgewählt werden."
      end

      it "does not cancel any invoice when ids param is blank, even though other invoices " \
        "exist in the default filter range" do
        invoice = Invoice.create!(group: group, title: "test", recipient: person)
        expect do
          delete :destroy, params: {group_id: group.id}
        end.not_to change { invoice.reload.state }
        expect(response).to redirect_to group_invoices_path(group, returning: true)
        expect(flash[:alert]).to include "Zuerst muss eine Rechnung ausgewählt werden."
        expect(invoice.reload.state).not_to eq "cancelled"
      end

      it "moves invoice to cancelled state" do
        invoice = Invoice.create!(group: group, title: "test", recipient: person)
        expect do
          travel(1.day) { delete :destroy, params: {group_id: group.id, ids: invoice.id} }
        end.to change { invoice.reload.updated_at }
        expect(response).to redirect_to group_invoices_path(group, returning: true)
        expect(flash[:notice]).to include "Rechnung wurde storniert."
        expect(invoice.reload.state).to eq "cancelled"
        expect(invoice.cancelled_at).to eq 1.day.from_now.to_date
      end

      it "cancels only the invoices of the run when all invoices are selected" do
        invoice_run = InvoiceRun.create!(title: "test", group: group, recipient_source: PeopleFilter.new)
        in_run = Invoice.create!(group: group, title: "test", recipient: person, invoice_run: invoice_run)
        outside_run = Invoice.create!(group: group, title: "test", recipient: person)

        delete :destroy, params: {group_id: group.id, invoice_run_id: invoice_run.id, ids: "all"}

        expect(in_run.reload.state).to eq "cancelled"
        expect(outside_run.reload.state).not_to eq "cancelled"
      end

      it "may move multiple invoices to cancelled state" do
        invoice = Invoice.create!(group: group, title: "test", recipient: person)
        other = Invoice.create!(group: group, title: "test", recipient: person)
        expect do
          travel 1.day do
            delete :destroy, params: {group_id: group.id, ids: [invoice.id, other.id].join(",")}
          end
        end.to change { other.reload.updated_at }
        expect(response).to redirect_to group_invoices_path(group, returning: true)
        expect(flash[:notice]).to include "2 Rechnungen wurden storniert."
        expect(other.reload.state).to eq "cancelled"
      end

      it "redirects to list and updates total" do
        invoice_run = InvoiceRun.create!(title: "test", group: group, recipient_source: PeopleFilter.new)
        invoice = Invoice.create!(group: group, title: "test", recipient: person, invoice_run: invoice_run)
        invoice.invoice_items.create!(name: :pens, count: 2, unit_cost: 10)

        other = Invoice.create!(group: group, title: "test", recipient: person, invoice_run: invoice_run)
        other.invoice_items.create!(name: :pens, count: 1, unit_cost: 10)
        invoice_run.update_total
        invoice_run.invoices.each(&:recalculate!)

        expect do
          travel(1.day) {
            delete :destroy, params: {group_id: group.id, invoice_run_id: invoice_run.id, ids: invoice.id}
          }
        end.to change { invoice.reload.updated_at }
          .and change { invoice_run.reload.amount_total }.from(30).to(10)
        expect(response).to redirect_to group_invoice_run_invoices_path(group, invoice_run, returning: true)
      end
    end

    it "POST#create stores unit cost of invoice items without vat" do
      allow(Settings.invoices.prices_include_vat).to receive(:enabled).and_return(true)
      group.invoice_config.update_columns(prices_include_vat: true)
      attrs = invoice_attrs.deep_merge(invoice_items_attributes: {"1" => {unit_cost: "10.81", vat_rate: "8.1"}})

      post :create, params: {group_id: group.id, ids: person.id, invoice_run: {title: "Title", invoice: attrs}}

      expect(InvoiceRun.last.invoices.first.invoice_items.find_by(name: "item1").unit_cost).to eq 10.0
    end
  end

  def invoice_attrs
    {
      recipient_ids: group.people.limit(2).collect(&:id).join(","),
      invoice_items_attributes: {"1" => {name: "item1", unit_cost: 1, count: 1},
                                 "2" => {name: "item2", unit_cost: 2, count: 1}}
    }
  end
end
