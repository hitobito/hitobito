# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Export::Tabular::InvoiceItems::List do
  let(:invoice) { invoices(:invoice) }
  let(:item) { invoice_items(:pens) }

  subject(:list) { described_class.new([item]) }

  it "exports the item attributes followed by those of its invoice" do
    expect(list.attributes).to eq [
      :name, :account, :cost_center, :count, :unit_cost, :cost, :vat_rate, :vat, :total,
      :title, :sequence_number, :state, :esr_number, :description,
      :recipient_id, :recipient_email, :recipient_address, :issued_at, :sent_at, :due_at,
      :recipient_company_name, :recipient_name, :recipient_first_name, :recipient_last_name,
      :recipient_address_care_of, :recipient_address_addition, :recipient_street,
      :recipient_housenumber,
      :recipient_postbox, :recipient_zip_code, :recipient_town, :recipient_country,
      :payee_name, :payee_street, :payee_housenumber, :payee_zip_code, :payee_town,
      :payee_country, :payee_iban
    ]
  end

  it "labels the item attributes with the invoice item translations" do
    expect(list.labels.first(9)).to eq [
      "Name", "Konto", "Kostenstelle", "Anzahl", "Preis", "Betrag", "MwSt.",
      "MwSt. Betrag", "Total"
    ]
  end

  it "labels the remaining attributes with the invoice translations" do
    expect(list.labels[9, 11]).to eq [
      "Titel", "Nummer", "Status", "Referenz Nummer", "Text", "Empfängernummer",
      "Empfänger E-Mail", "Empfänger Adresse", "Gestellt am", "Verschickt am", "Fällig am"
    ]
    expect(list.labels.last(7)).to eq [
      "Zahlungsempfänger Name", "Zahlungsempfänger Strasse", "Zahlungsempfänger Hausnummer",
      "Zahlungsempfänger PLZ", "Zahlungsempfänger Ort", "Zahlungsempfänger Land",
      "Zahlungsempfänger IBAN"
    ]
  end

  it "does not export the aggregated amounts and payments of the invoice" do
    expect(list.attributes).not_to include(:amount_paid, :cost_centers, :accounts, :payments)
  end

  describe "csv" do
    let(:csv) do
      CSV.parse(described_class.csv(invoice.invoice_items),
        headers: true, col_sep: Settings.csv.separator)
    end

    it "writes one row per invoice item" do
      expect(csv.size).to eq invoice.invoice_items.count
      expect(csv.size).to eq 2
    end

    it "repeats the invoice data on every row" do
      expect(csv.pluck("Titel").uniq).to eq [invoice.title]
      expect(csv.pluck("Nummer").uniq).to eq [invoice.sequence_number]
      expect(csv.pluck("Empfänger E-Mail").uniq).to eq [invoice.recipient_email]
      expect(csv.pluck("Empfängernummer").uniq).to eq [invoice.recipient_id.to_s]
    end

    it "writes the amounts of the individual item" do
      row = csv.find { |r| r["Anzahl"] == "3" }
      expect(row.to_h.slice("Preis", "Betrag", "MwSt.", "MwSt. Betrag", "Total"))
        .to eq({"Preis" => "1.50", "Betrag" => "4.50", "MwSt." => "8.0",
                "MwSt. Betrag" => "0.36", "Total" => "4.86"})
    end

    it "writes the item name in the language of the recipient" do
      item.update!(name_fr: "stylos")
      invoice.recipient.update!(language: :fr)

      expect(csv.pluck(0)).to include "stylos"
    end

    it "writes the item name in the language of the user without recipient" do
      item.update!(name_fr: "stylos")
      invoice.update_columns(recipient_id: nil, recipient_type: nil)

      expect(csv.pluck(0)).to include "pens"
    end
  end

  describe "xlsx" do
    let(:worksheet) do
      sheet = nil
      allow_any_instance_of(Axlsx::Workbook).to receive(:add_worksheet)
        .and_wrap_original do |m, *args, &block|
          m.call(*args) do |s|
            block.call(s)
            sheet = s
          end
        end
      described_class.xlsx([item])
      sheet
    end

    it "writes the invoice dates as date cells" do
      invoice.update_columns(issued_at: Date.new(2026, 1, 15), sent_at: Date.new(2026, 1, 16),
        due_at: Date.new(2026, 2, 15))
      date_num_fmt_id = 14
      data_row = worksheet.rows.last

      {issued_at: Date.new(2026, 1, 15), sent_at: Date.new(2026, 1, 16),
       due_at: Date.new(2026, 2, 15)}.each do |attr, date|
        cell = data_row.cells[list.attributes.index(attr)]
        expect(cell.value).to eq date
        expect(worksheet.workbook.styles.cellXfs[cell.style].numFmtId).to eq date_num_fmt_id
      end
    end
  end
end
