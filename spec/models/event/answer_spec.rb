# frozen_string_literal: true

#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.
require "spec_helper"

describe Event::Answer do
  let(:question) { event_questions(:top_ov) }
  let(:participation) { question.event.participations.first }

  subject(:answer) { described_class.new(participation:, question:) }

  context "with required question" do
    before { question.update!(required: true) }

    it "validates required answer" do
      answer.participation.enforce_required_answers = true
      expect(answer).not_to be_valid
      expect(answer.errors[:answer]).to include("muss ausgefüllt werden")
    end
  end

  context "with custom validation on question" do
    it "calls the questions custom validation implementation" do
      expect(question).to receive(:validate_answer)
      expect(answer).to be_valid
    end
  end

  context "with question specific values" do
    it "calls the questions custom before_validation implementation" do
      expect(question).to receive(:before_validate_answer).and_return(true)
      answer.update!(answer: "Test")
      expect(answer.answer).to eq("Test")
    end
  end

  context ".list" do
    context "with alphabetic sort turned on" do
      around do |example|
        original = Event::Question.default_sort_alphabetically
        Event::Question.default_sort_alphabetically = true
        example.run
        Event::Question.default_sort_alphabetically = original
      end

      it "orders questions without position alphabetically and includes translations" do
        Event::Question.update_all(position: nil)
        participation.init_answers
        ids = participation.answers.pluck(:id)

        list = []
        expect do
          list = participation.answers.list.to_a
          expect(list.map { |a| a.question.question })
            .to eq(["GA oder Halbtax?", "Ich bin Vegetarier", "Sonst noch was?"])
          expect(list.map(&:id)).to match_array(ids)
        end.to make(3).db_queries
      end
    end

    context "with alphabetic sort turned off (by default)" do
      it "orders by question position and includes translations" do
        participation.init_answers
        ids = participation.answers.pluck(:id)

        list = []
        expect do
          list = participation.answers.list.to_a
          expect(list.map { |a| a.question.question })
            .to eq(["GA oder Halbtax?", "Sonst noch was?", "Ich bin Vegetarier"])
          expect(list.map(&:id)).to match_array(ids)
        end.to make(3).db_queries
      end
    end

    context "paper trails", versioning: true do
      it "sets main to participation on create with event update" do
        expect do
          participation.answers.create!(answer: "Foo", question: participation.event.questions.first)
        end.to change { PaperTrail::Version.count }.by(1)

        version = PaperTrail::Version.order(:created_at, :id).last
        expect(version.event).to eq("update")
        expect(version.main).to eq(participation)
      end

      it "sets main to participation on update" do
        answer = participation.answers.create!(answer: "Foo", question: participation.event.questions.first)
        expect do
          answer.update!(answer: "some other answer, still wrong tho")
        end.to change { PaperTrail::Version.count }.by(1)

        version = PaperTrail::Version.order(:created_at, :id).last
        expect(version.event).to eq("update")
        expect(version.main).to eq(participation)
      end
    end
  end

  describe "answer escaping" do
    it "should return unescaped answer when calling #answer" do
      answer.answer = "Some answer\\u002C containing a comma"
      expect(answer.answer).to eql("Some answer, containing a comma")
    end

    it "should return escaped answer when calling #escaped_answer" do
      answer.answer = "Some answer\\u002C containing a comma"
      expect(answer.escaped_answer).to eql("Some answer\\u002C containing a comma")
    end
  end
end
