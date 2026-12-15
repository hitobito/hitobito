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

    before do
      allow(Settings.invoices.prices_include_vat).to receive(:enabled).and_return(true)
      group.invoice_config.update_columns(prices_include_vat: true)
    end

    it "calculates totals from unit cost including vat" do
      get :new, xhr: true, params: {group_id: group.id, invoice: {invoice_items_attributes: {
        "0" => {name: "pen", unit_cost: "10.81", vat_rate: "8.1", count: "2"}
      }}}

      expect(controller.send(:entry).invoice_items.first.unit_cost).to eq 10.0
    end

    it "calculates totals of invoice run from unit cost including vat" do
      get :new, xhr: true, params: {group_id: group.id, invoice_run: {invoice: {invoice_items_attributes: {
        "0" => {name: "pen", unit_cost: "10.81", vat_rate: "8.1", count: "2"}
      }}}}

      expect(controller.send(:entry).invoice_items.first.unit_cost).to eq 10.0
    end
  end

  context "with persisted dynamic invoice item" do
    let(:user) { people(:bottom_member) }
    let(:invoice) { Fabricate(:invoice, group: group, recipient: people(:bottom_member)) }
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
      ).tap(&:recalculate!).tap { _1.update_columns(count: 5) }
    end

    def recalculate(item_attrs)
      get :new, xhr: true, params: {group_id: group.id, invoice: {invoice_items_attributes: {
        "0" => {name: "pen", unit_cost: "2.00", count: "3"},
        "1" => {name: "Mitgliederbeitrag"}.merge(item_attrs)
      }}}
      controller.send(:entry)
    end

    it "includes persisted cost of dynamic item in total" do
      expect(recalculate(id: item.id).calculated[:total]).to eq 58.50
    end

    it "applies submitted vat rate to persisted cost of dynamic item" do
      expect(recalculate(id: item.id, vat_rate: "10").calculated[:total]).to eq 63.75
    end

    it "excludes dynamic item marked for destruction" do
      expect(recalculate(id: item.id, _destroy: "1").calculated[:total]).to eq 6.0
    end

    it "ignores dynamic item of invoice in other group" do
      invoice.update_columns(group_id: groups(:top_layer).id)

      expect(recalculate(id: item.id).calculated[:total]).to eq 6.0
    end
  end
end
