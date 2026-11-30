#  Copyright (c) 2017-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Invoices::RecalculateController do
  let(:group) { groups(:bottom_layer_one) }

  before { sign_in(user) }

  describe "authorization" do
    context "as person with finance role" do
      let(:user) { Fabricate(Group::BottomLayer::Member.sti_name.to_sym, group: group).person }

      it "may recalculate when person has finance permission on layer group" do
        get :new, xhr: true, params: {group_id: group.id}
        expect(response).to be_successful
      end

      it "may recalculate when position is an invoice item" do
        controller = described_class.new
        controller.params = {group_id: invoices(:invoice).group.id,
          _method: :patch,
          invoice: {
            invoice_items_attributes: {
              "0" => {
                name: "Mitgliederbeitrag",
                id: invoice_items(:pens).id
              }
            }
          }}

        expect { controller.send(:entry) }.not_to raise_error
      end
    end

    context "as person without finance role" do
      let(:user) { Fabricate(Group::BottomLayer::BasicPermissionsOnly.sti_name.to_sym, group: group).person }

      it "may not recalculate when person has no finance permission on layer group" do
        get :new, xhr: true, params: {group_id: group.id}
        expect(response).to have_http_status(403)
      end
    end
  end

  context "with prices including vat" do
    let(:user) { people(:bottom_member) }
    let(:item_attrs) { {name: "pen", unit_cost: "9.25", unit_cost_gross: "10.00", vat_rate: "8.1", count: "100"} }

    it "calculates totals from gross unit cost" do
      get :new, xhr: true, params: {group_id: group.id, invoice: {
        prices_include_vat: "true", invoice_items_attributes: {"0" => item_attrs}
      }}

      expect(controller.send(:entry).calculated[:total]).to eq 1000
    end

    it "calculates totals of invoice run from gross unit cost" do
      get :new, xhr: true, params: {group_id: group.id, invoice_run: {
        invoice: {prices_include_vat: "true", invoice_items_attributes: {"0" => item_attrs}}
      }}

      expect(controller.send(:entry).calculated[:total]).to eq 1000
    end

    it "calculates totals from net unit cost for invoices without prices including vat" do
      get :new, xhr: true, params: {group_id: group.id, invoice: {
        prices_include_vat: "false", invoice_items_attributes: {"0" => item_attrs}
      }}

      expect(controller.send(:entry).calculated[:total]).to eq BigDecimal("999.95")
    end
  end
end
