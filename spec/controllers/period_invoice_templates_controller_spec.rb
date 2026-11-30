#  Copyright (c) 2026, Hitobito AG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe PeriodInvoiceTemplatesController do
  let(:period_invoice_template) { Fabricate(:period_invoice_template) }

  before do
    sign_in(people(:top_leader))
  end

  context "feature gate enabled" do
    around do |example|
      original = Settings.groups.period_invoice_templates.enabled
      Settings.groups.period_invoice_templates.enabled = true
      Rails.application.reload_routes!
      example.run
      Settings.groups.period_invoice_templates.enabled = original
      Rails.application.reload_routes!
    end

    it "GET#new populates from source if source_id is passed" do
      get :new, params: {group_id: Group.root.id, source_id: period_invoice_template.id}
      template = assigns(:period_invoice_template)
      expect(template.name).to eq period_invoice_template.name
      expect(template.start_on).to eq period_invoice_template.end_on + 1.day
      expect(template.items.first.name).to eq period_invoice_template.items.first.name
    end

    it "GET#index does list period invoice templates" do
      get :index, params: {group_id: Group.root.id}
      expect(assigns(:period_invoice_templates)).to include(period_invoice_template)
    end

    it "POST#create creates a new period invoice template" do
      start = Time.zone.today
      expect do
        post :create, params: {
          group_id: Group.root.id,
          period_invoice_template: {
            name: "Test",
            start_on: start,
            recipient_source_attributes: {
              type: GroupsFilter.name,
              group_type: Group::BottomLayer.name
            },
            items_attributes: {
              "0": {
                name: "Invoice item",
                type: PeriodInvoiceTemplate::RoleCountItem.name,
                dynamic_cost_parameters: {
                  unit_cost: 10,
                  role_types: [Group::BottomLayer::Member.name]
                }
              }
            }
          }
        }
      end.to change { PeriodInvoiceTemplate.count }.by 1
      expect(flash[:notice]).to eq "Sammelrechnung <i>Test</i> wurde erfolgreich erstellt."
      entry = PeriodInvoiceTemplate.last
      expect(entry.recipient_source_type).to eq GroupsFilter.name
      expect(entry.recipient_source.group_type).to eq Group::BottomLayer.name
      expect(entry.recipient_source.active_at).to eq start
      expect(entry.recipient_source.parent_id).to eq Group.root.id
    end

    it "POST#create allows to translate the invoice item" do
      start = Time.zone.today
      expect do
        post :create, params: {
          group_id: Group.root.id,
          period_invoice_template: {
            name: "Test",
            start_on: start,
            recipient_source_attributes: {
              type: GroupsFilter.name,
              group_type: Group::BottomLayer.name
            },
            items_attributes: {
              "0": {
                name: "Invoice item",
                name_fr: "Position 1",
                type: PeriodInvoiceTemplate::RoleCountItem.name,
                dynamic_cost_parameters: {
                  unit_cost: 10,
                  role_types: [Group::BottomLayer::Member.name]
                }
              }
            }
          }
        }
      end.to change { PeriodInvoiceTemplate.count }.by 1
      entry = PeriodInvoiceTemplate.last
      expect(entry.items.first.name).to eq "Invoice item"
      expect(entry.items.first.name_fr).to eq "Position 1"
    end

    it "POST#create validates inputs" do
      expect do
        post :create, params: {
          group_id: Group.root.id,
          period_invoice_template: {
            # name: "Test",
            # start_on: Time.zone.now,
            # recipient_source_attributes: {
            #   type: GroupsFilter.name,
            #   group_type: Group::BottomLayer.name
            # },
            items_attributes: {
              "0": {
                # name: "Invoice item",
                type: PeriodInvoiceTemplate::RoleCountItem.name,
                dynamic_cost_parameters: {
                  # unit_cost: 10,
                  # role_types: [Group::BottomLayer::Member.name]
                }
              }
            }
          }
        }
      end.not_to change { PeriodInvoiceTemplate.count }
      period_invoice_template = assigns(:period_invoice_template)
      expect(period_invoice_template).not_to be_valid
      expect(period_invoice_template.errors.messages).to eq({
        name: ["muss ausgefüllt werden"],
        start_on: ["muss ausgefüllt werden"],
        "items.name": ["muss ausgefüllt werden"],
        "items.unit_cost": ["muss ausgefüllt werden"],
        "items.role_types": ["muss ausgefüllt werden"]
      })
    end

    it "PUT#update updates period invoice template" do
      expect do
        post :update, params: {
          group_id: Group.root.id,
          id: period_invoice_template.id,
          period_invoice_template: {
            name: "Updated Name"
          }
        }
      end.to change { period_invoice_template.reload.name }
      expect(flash[:notice]).to eq "Sammelrechnung <i>Updated Name</i> wurde erfolgreich aktualisiert."
    end

    it "PUT#update updates connected recipient source" do
      start = Date.yesterday
      expect do
        post :update, params: {
          group_id: Group.root.id,
          id: period_invoice_template.id,
          period_invoice_template: {
            start_on: start,
            recipient_source_attributes: {
              type: GroupsFilter.name,
              group_type: Group::TopLayer.name
            }
          }
        }
      end.to change { period_invoice_template.reload.recipient_source.group_type }
      entry = period_invoice_template.reload
      expect(entry.recipient_source_type).to eq GroupsFilter.name
      expect(entry.recipient_source.group_type).to eq Group::TopLayer.name
      expect(entry.recipient_source.active_at).to eq start
      expect(entry.recipient_source.parent_id).to eq Group.root.id
    end

    context "with prices including vat" do
      render_views

      let(:dom) { Capybara::Node::Simple.new(response.body) }

      before { Group.root.invoice_config.update_columns(prices_include_vat: true) }

      before do
        period_invoice_template.items.first.update!(vat_rate: 8.1,
          dynamic_cost_parameters: {unit_cost: "10", role_types: [Group::BottomLayer::LocalGuide.name]})
      end

      it "GET#edit shows net unit cost of template created without prices including vat" do
        get :edit, params: {group_id: Group.root.id, id: period_invoice_template.id}

        expect(dom).to have_css "input[name$='[dynamic_cost_parameters][unit_cost]'][value='10.00']"
        expect(dom).not_to have_css "input[name$='[dynamic_cost_parameters][unit_cost_gross]']"
      end

      it "GET#edit shows gross unit cost of template with prices including vat" do
        period_invoice_template.update_columns(prices_include_vat: true)

        get :edit, params: {group_id: Group.root.id, id: period_invoice_template.id}

        expect(dom).to have_css "input[name$='[dynamic_cost_parameters][unit_cost_gross]'][value='10.81']"
        expect(dom).to have_css "input[placeholder='Preis inkl. MWSt.*']"
      end

      it "GET#new with source_id takes the current vat mode of the layer" do
        get :new, params: {group_id: Group.root.id, source_id: period_invoice_template.id}

        expect(assigns(:period_invoice_template).prices_include_vat).to eq true
        expect(dom).to have_css "input[name$='[dynamic_cost_parameters][unit_cost_gross]'][value='10.81']"
      end

      it "PUT#update stores gross unit cost and derives net unit cost" do
        period_invoice_template.update_columns(prices_include_vat: true)
        item = period_invoice_template.items.first

        put :update, params: {group_id: Group.root.id, id: period_invoice_template.id,
                              period_invoice_template: {prices_include_vat: "true", items_attributes: {"0" => {
                                id: item.id, vat_rate: "8.1",
                                dynamic_cost_parameters: {unit_cost_gross: "10.81", role_types: item.role_types}
                              }}}}

        expect(item.reload.unit_cost).to eq 10.0
        expect(item.unit_cost_gross).to eq BigDecimal("10.81")
      end
    end
  end

  context "feature gate disabled" do
    around do |example|
      original = Settings.groups.period_invoice_templates.enabled
      Settings.groups.period_invoice_templates.enabled = false
      Rails.application.reload_routes!
      example.run
      Settings.groups.period_invoice_templates.enabled = original
      Rails.application.reload_routes!
    end

    it "doesn't allow index when feature toggle is disabled" do
      expect {
        get :index, params: {group_id: Group.root.id}
      }.to raise_error(ActionController::UrlGenerationError)
    end
  end
end
