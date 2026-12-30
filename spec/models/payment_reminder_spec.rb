#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.
require "spec_helper"

describe PaymentReminder do
  let(:draft) { invoices(:invoice) }
  let(:sent) { invoices(:sent) }

  it "stores reminder texts of any length" do
    expect(PaymentReminder.columns_hash["text"].type).to eq :text
    reminder = Fabricate.build(:payment_reminder, invoice: sent, due_at: sent.due_at + 2.weeks)
    reminder.text = ("BEZAHLEN BITTE JETZT." * 50)

    expect(reminder.text.length).to be > 1000
    expect(reminder).to be_valid
  end

  it "creating a payment_reminder updates invoice" do
    due_at = sent.due_at + 2.weeks
    expect do
      Fabricate(:payment_reminder, invoice: sent, due_at: due_at)
    end.to change { [sent.due_at, sent.state] }
    expect(sent.due_at).to eq due_at
    expect(sent.state).to eq "reminded"
  end

  it "first payment_reminder stores original due_at of invoice" do
    original_due_at = sent.due_at
    Fabricate(:payment_reminder, invoice: sent, due_at: sent.due_at + 2.weeks)
    expect(sent.original_due_at).to eq original_due_at
  end

  it "further payment_reminders keep original due_at of invoice" do
    original_due_at = sent.due_at
    Fabricate(:payment_reminder, invoice: sent, due_at: sent.due_at + 2.weeks, level: 1)
    Fabricate(:payment_reminder, invoice: sent, due_at: sent.due_at + 2.weeks, level: 2)
    expect(sent.original_due_at).to eq original_due_at
  end

  it "does not update due_at" do
    reminder = Fabricate(:payment_reminder, invoice: sent, due_at: sent.due_at + 2.weeks)

    expect do
      reminder.update!(due_at: sent.due_at + 3.weeks)
    end.not_to change { reminder.reload.due_at }
  end

  describe "validations" do
    it "validates invoice is in state sent" do
      reminder = Invoice.new.payment_reminders.build
      expect(reminder).to have(1).error_on(:invoice)
    end

    it "validates due_at is set" do
      reminder = sent.payment_reminders.build
      expect(reminder).to have(1).error_on(:due_at)
    end

    it "validates due_at is after invoice.due_date" do
      reminder = sent.payment_reminders.build(due_at: sent.due_at)
      expect(reminder).to have(1).error_on(:due_at)
    end

    context "on update" do
      let!(:reminder) { Fabricate(:payment_reminder, invoice: sent, due_at: sent.due_at + 2.weeks) }

      it "does not validate invoice state" do
        sent.update_columns(state: "payed")

        expect(reminder.reload).to be_valid
      end

      it "does not validate due_at" do
        sent.update_columns(due_at: sent.due_at + 3.weeks)

        expect(reminder.reload).to be_valid
      end
    end
  end
end
