require "spec_helper"

describe InvoiceItem do
  let(:invoice) { invoices(:invoice) }

  class InvoiceItem::NilCostDynamic < ::InvoiceItem
    self.dynamic = true

    def dynamic_cost
      nil
    end
  end

  it "can calculate total, cost and vat" do
    item = InvoiceItem.new(invoice: invoice,
      name: :pens,
      count: 3,
      unit_cost: 1,
      vat_rate: 4)

    expect(item.total).to eq 3.12
    expect(item.cost).to eq 3
    expect(item.vat).to eq 0.12
  end

  it "calculates with 1 as default count" do
    item = InvoiceItem.new(invoice: invoice,
      name: :pens,
      unit_cost: 1,
      vat_rate: 4)
    expect(item.total).to eq 1.04
    expect(item.cost).to eq 1
    expect(item.vat).to eq 0.04
  end

  it "calculates without vat if vat_rate is missing" do
    item = InvoiceItem.new(invoice: invoice,
      name: :pens,
      unit_cost: 1)
    expect(item.total).to eq 1
    expect(item.cost).to eq 1
    expect(item.vat).to eq 0
  end

  it "calculates to 0 if unit_cost is 0" do
    item = InvoiceItem.new(invoice: invoice,
      name: :pens,
      unit_cost: 0)
    expect(item.total).to eq 0
    expect(item.cost).to eq 0
    expect(item.vat).to eq 0
  end

  it "calculates to 0 if unit_cost is nil" do
    item = InvoiceItem.new(invoice: invoice,
      name: :pens,
      unit_cost: nil)
    expect(item.total).to eq 0
    expect(item.cost).to eq 0
    expect(item.vat).to eq 0
  end

  it "calculates to 0 if count is nil" do
    item = InvoiceItem.new(invoice: invoice,
      name: :pens,
      unit_cost: 1,
      count: nil)
    expect(item.total).to eq 0
    expect(item.cost).to eq 0
    expect(item.vat).to eq 0
  end

  describe "recalculating" do
    let(:new_invoice) do
      Fabricate(:invoice, group: invoice.group, recipient: people(:bottom_member),
        invoice_items_attributes: {
          "0" => {
            name: :pens,
            count: 1,
            unit_cost: 10
          }
        })
    end
    let(:item) { new_invoice.invoice_items.first }

    it "recalculates invoice after update count" do
      expect {
        item.update!(count: 2)
        new_invoice.reload
      }.to change { new_invoice.total }.from(10).to(20)
    end

    it "recalculates invoice after update unit_cost" do
      expect {
        item.update!(unit_cost: 20)
        new_invoice.reload
      }.to change { new_invoice.total }.from(10).to(20)
    end

    it "does not recalculate invoice after update name" do
      expect {
        item.update!(name: :utensils)
        new_invoice.reload
      }.to change { new_invoice.attributes }
    end

    it "recalculates invoice run" do
      invoice_run = InvoiceRun.create!(group: invoice.group, title: new_invoice.title,
        recipient_source: PeopleFilter.new)
      new_invoice.update!(invoice_run: invoice_run)
      invoice_run.update_total
      expect {
        item.update!(unit_cost: 20)
        invoice_run.reload
      }.to change { invoice_run.amount_total }.from(10).to(20)
    end
  end

  context "dynamic invoice item" do
    it "returns nil vat for nil dynamic cost" do
      new_invoice = Fabricate(:invoice, group: invoice.group, recipient: people(:bottom_member),
        invoice_items_attributes: {
          "0" => {
            name: :pens,
            count: 1,
            unit_cost: 0,
            vat_rate: 10,
            type: "InvoiceItem::NilCostDynamic"
          }
        })

      item = new_invoice.invoice_items.first

      expect(item.vat).to be_nil
    end

    it "returns nil total for nil dynamic cost" do
      new_invoice = Fabricate(:invoice, group: invoice.group, recipient: people(:bottom_member),
        invoice_items_attributes: {
          "0" => {
            name: :pens,
            count: 1,
            unit_cost: 0,
            vat_rate: 10,
            type: "InvoiceItem::NilCostDynamic"
          }
        })

      item = new_invoice.invoice_items.first

      expect(item.total).to be_nil
    end
  end

  context "with prices including vat" do
    let(:invoice) { Invoice.new(prices_include_vat: true) }
    let(:item) do
      InvoiceItem.new(invoice:, name: :pens, unit_cost_gross: 10, vat_rate: 8.1, count: 100)
    end

    it "calculates cost from gross unit cost without multiplying rounding differences" do
      expect(item.cost).to be_nil
      expect(item.total.round(2)).to eq BigDecimal("1000.00")
      expect(item.cost).to eq BigDecimal("925.07")
      expect(InvoiceItems::Calculation.round(item.total)).to eq 1000
    end

    it "derives net unit cost before validation" do
      item.valid?

      expect(item.unit_cost).to eq BigDecimal("9.25")
    end

    it "calculates from net unit cost if gross unit cost is missing" do
      item = InvoiceItem.new(invoice:, name: :pens, unit_cost: 9.25, vat_rate: 8.1, count: 100)

      expect(item.recalculate.cost).to eq 925
    end

    it "ignores gross unit cost if invoice prices do not include vat" do
      invoice.prices_include_vat = false
      item.unit_cost = 9.25

      expect(item.recalculate.cost).to eq 925
    end

    it "recalculates invoice after update of gross unit cost" do
      new_invoice = Fabricate(:invoice, group: invoices(:invoice).group,
        recipient: people(:bottom_member), prices_include_vat: true,
        invoice_items_attributes: {"0" => {name: :pens, count: 1, unit_cost_gross: 10, vat_rate: 8.1}})
      item = new_invoice.invoice_items.first

      expect {
        item.update!(unit_cost_gross: 20)
        new_invoice.reload
      }.to change { new_invoice.total }.from(10).to(20)
      expect(item.reload.unit_cost).to eq BigDecimal("18.50")
    end
  end
end
