# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Event::ApiRegistration::Answers do
  let(:event) { events(:top_event) }
  let!(:text) { Fabricate(:event_question, event:, question: "Allergien?") }
  let!(:radio) do
    Fabricate(:event_question, event:, question: "Essen?", choices: "Vegi,Fleisch",
      choices_fr: "Végé,Viande")
  end
  let!(:multiple) do
    Fabricate(:event_question, event:, question: "Tage?", choices: "Mo,Di,Mi",
      multiple_choices: true)
  end
  let(:submitted) do
    [
      {question_id: text.id, answer: "Nüsse"},
      {question_id: radio.id, answer: "Fleisch"},
      {question_id: multiple.id, answer: ["Mo", "Mi"]}
    ]
  end

  def validate
    answers = described_class.new(event, submitted)
    answers.validate
    answers.errors.details[:answers].pluck(:error)
  end

  describe "#validate" do
    it "accepts text, a choice and a list of choices" do
      expect(validate).to be_empty
    end

    it "accepts string keys, surrounding spaces and missing optional answers" do
      submitted.replace([{"question_id" => radio.id.to_s, "answer" => " Vegi "}])
      expect(validate).to be_empty
    end

    it "accepts a single choice for multiple choice questions" do
      submitted[2][:answer] = "Di"
      expect(validate).to be_empty
    end

    it "matches choices in the current locale" do
      submitted.replace([{question_id: radio.id, answer: "Viande"}])
      expect(I18n.with_locale(:fr) { validate }).to be_empty
      expect(validate).to eq [:invalid_answer]
    end

    it "rejects questions of other events" do
      other = Fabricate(:event_question, event: events(:top_course))
      submitted << {question_id: other.id, answer: "x"}
      expect(validate).to eq [:unknown_question]
    end

    it "rejects admin questions" do
      admin = Fabricate(:event_question, event:, admin: true)
      submitted << {question_id: admin.id, answer: "x"}
      expect(validate).to eq [:unknown_question]
    end

    it "rejects questions answered twice" do
      submitted << {question_id: text.id, answer: "Milch"}
      expect(validate).to eq [:duplicate_question]
    end

    it "rejects unknown choices" do
      submitted[1][:answer] = "Fisch"
      submitted[2][:answer] = ["Mo", "So"]
      expect(validate).to eq [:invalid_answer, :invalid_answer]
    end

    it "rejects choices given by position" do
      submitted[1][:answer] = 1
      submitted[2][:answer] = ["0", "2"]
      expect(validate).to eq [:invalid_answer, :invalid_answer]
    end

    it "rejects several choices for single choice questions" do
      submitted[1][:answer] = ["Vegi", "Fleisch"]
      expect(validate).to eq [:invalid_answer]
    end

    it "rejects repeated choices" do
      submitted[2][:answer] = ["Di", "Di"]
      expect(validate).to eq [:invalid_answer]
    end

    it "rejects non text answers to free text questions" do
      submitted[0][:answer] = 42
      expect(validate).to eq [:invalid_answer]
    end

    it "applies the rules of the question type" do
      allow_any_instance_of(Event::Question::Default).to receive(:validate_answer) do |_, answer|
        answer.errors.add(:answer, :invalid) if answer.question == text
      end
      expect(validate).to eq [:invalid_answer]
    end

    it "requires answers to required questions" do
      text.update!(required: true)
      multiple.update!(required: true)
      submitted[0][:answer] = " "
      submitted[2][:answer] = []
      expect(validate).to eq [:required, :required]
    end
  end

  describe "#assign_to" do
    let(:participation) do
      event.participations.new(participant: people(:bottom_member)).tap do |p|
        p.roles.build(type: Event::Role::Participant.sti_name, participation: p)
      end
    end

    def answer_for(question)
      participation.answers.find { |a| a.question_id == question.id }.answer
    end

    it "stores choices of the current locale as text in the given locale" do
      described_class.new(event, submitted).assign_to(participation, :fr)
      participation.save!

      expect(answer_for(text)).to eq "Nüsse"
      expect(answer_for(radio)).to eq "Viande"
      expect(answer_for(multiple)).to eq "Mo, Mi"
    end

    it "stores choices given in french in german" do
      I18n.with_locale(:fr) do
        described_class.new(event, [{question_id: radio.id, answer: "Viande"}])
          .assign_to(participation, :de)
      end

      expect(answer_for(radio)).to eq "Fleisch"
    end

    it "builds answers for unanswered questions and enforces required answers" do
      text.update!(required: true)
      described_class.new(event, submitted.drop(1)).assign_to(participation, :de)

      expect(participation.answers.map(&:question_id)).to include(text.id)
      expect(participation).not_to be_valid
    end
  end
end
