#  Copyright (c) 2012-2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe BackgroundJobs::HandlerFilter do
  let(:filter_parameters) { [:token, :iban] }

  context "with a delayed job" do
    let(:handler) do
      <<~YAML
        --- !ruby/object:Not::Loaded
        person_id: 42
        token: secret
        invoice_attributes:
          iban: CH9300762011623852957
          title: Membership
      YAML
    end

    it "masks sensitive values on every level without instantiating the job" do
      expect(described_class.new(filter_parameters).filter(handler)).to eq(<<~YAML)
        --- !ruby/object:Not::Loaded
        person_id: 42
        token: '[FILTERED]'
        invoice_attributes:
          iban: '[FILTERED]'
          title: Membership
      YAML
    end
  end

  context "with an active job" do
    let(:handler) do
      ActiveJob::QueueAdapters::DelayedJobAdapter::JobWrapper.new(
        "job_class" => "SomeJob", "arguments" => [42, {"token" => "secret", "note" => "visible"}]
      ).to_yaml
    end

    it "masks sensitive values in the arguments" do
      filtered = YAML.unsafe_load(described_class.new(filter_parameters).filter(handler))

      expect(filtered.job_data["arguments"]).to eq([42, {"token" => "[FILTERED]", "note" => "visible"}])
    end
  end

  context "with a mail job" do
    let(:handler) do
      <<~YAML
        --- !ruby/object:MailingLists::BulkMail::BounceMessageForwardJob
        message: !ruby/object:Mail::Message
          body: Dear Anna
        message_id: 42
      YAML
    end

    it "masks the whole message but keeps its id" do
      expect(described_class.new(filter_parameters).filter(handler)).to eq(<<~YAML)
        --- !ruby/object:MailingLists::BulkMail::BounceMessageForwardJob
        message: '[FILTERED]'
        message_id: 42
      YAML
    end
  end

  context "with a handler truncated within a quoted value" do
    let(:handler) { "--- !ruby/object:Not::Loaded\ntoken: \"secr" }

    it "masks the whole handler" do
      expect(described_class.new(filter_parameters).filter(handler)).to eq("[FILTERED]")
    end
  end
end
