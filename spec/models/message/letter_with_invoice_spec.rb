# frozen_string_literal: true

#  Copyright (c) 2021, Hitobito AG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Message::LetterWithInvoice do
  let(:invoice_attrs) {
    {
      "invoice_items_attributes" => {
        "1" => {"name" => "Mitgliedsbeitrag 2021", "_destroy" => "false"}
      }
    }
  }

  it "new record accepts invoice_attributes" do
    subject.mailing_list = mailing_lists(:leaders)
    subject.invoice_attributes = invoice_attrs
    expect(subject.invoice.invoice_items.first.name).to eq "Mitgliedsbeitrag 2021"
  end

  it "builds invoice with the stored vat mode" do
    subject.mailing_list = mailing_lists(:leaders)
    subject.invoice_attributes = invoice_attrs

    expect(subject.invoice.prices_include_vat).to eq false

    subject.invoice_attributes = invoice_attrs.merge("prices_include_vat" => "true")
    subject.instance_variable_set(:@invoice, nil)

    expect(subject.invoice.prices_include_vat).to eq true
  end

  it "persisted record accepts updates to invoice_attributes" do
    message = messages(:with_invoice)
    message.update(invoice_attributes: invoice_attrs)
    expect(message.reload.invoice.invoice_items.first.name).to eq "Mitgliedsbeitrag 2021"
  end

  it "builds valid invoice_run" do
    message = messages(:with_invoice)
    expect(message.build_invoice_run(message.invoice_run_attributes)).to be_valid
    message.save
    expect(message.invoice_run).to be_persisted
  end

  describe "reading recipients and invoices" do
    let(:recipient) { people(:bottom_member) }
    let(:group) { groups(:top_layer) }

    subject { messages(:with_invoice) }

    context "without invoice run" do
      it "#invoice_for builds valid invoice" do
        invoice = subject.invoice_for(recipient)
        expect(invoice).to be_valid
        expect(invoice).to be_new_record
        expect(invoice.recipient_name).to be_present
      end

      it "#recipients uses recipients from mailing_list" do
        Fabricate(:subscription, subscriber: recipient, mailing_list: subject.mailing_list)
        expect(subject.recipients).to have(1).items
      end
    end

    context "with invoice run" do
      before do
        run = InvoiceRun.create(group: group, title: "title", recipient_source: PeopleFilter.new)
        run.invoices.create!(title: :title, recipient: recipient, total: 10, group: group)
        subject.invoice_run_id = run.id
      end

      it "#invoice_for loads persisted invoice" do
        invoice = subject.invoice_for(recipient)
        expect(invoice).to be_persisted
        expect(invoice.recipient_name).to be_present
      end

      it "#recipients uses invoice recipients" do
        expect(subject.recipients).to have(1).item
      end

      it "#recipients only considers Person.with_address" do
        recipient.update(street: nil)
        expect(subject.recipients).to be_empty
      end
    end
  end

  context "invoice items" do
    let(:letter) { messages(:with_invoice) }
    let(:invalid_invoice_item_attrs) { {"name" => "Invalid Item", "count" => nil, "unit_cost" => nil} }

    it "validates invoice items" do
      letter.invoice_attributes["invoice_items_attributes"][2] = invalid_invoice_item_attrs

      expect(letter).not_to be_valid

      expect(letter.errors.map(&:type)).to eq [:invoice_items_invalid]
    end

    it "requires at least one item" do
      letter.invoice_attributes = {}

      expect(letter).not_to be_valid

      expect(letter.errors.map(&:type)).to eq [:invoice_items_required]
    end
  end
end
