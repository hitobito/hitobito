# frozen_string_literal: true

#  Copyright (c) 2012-2020, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Event::Question::Default do
  subject { described_class.new(question: "Is this a Spec") }

  context "has validations" do
    it "is invalid without question" do
      subject.question = ""

      is_expected.to be_invalid
    end

    it "is valid without choices" do
      expect(subject.choice_items).to be_empty
      expect(subject.deserialized_choices).to be_empty

      is_expected.to be_valid
    end

    it "is valid with several choices" do
      subject.choices = "ja,nein,vielleicht"
      expect(subject.choice_items).to have(3).items
      expect(subject.deserialized_choices).to have(3).items

      is_expected.to be_valid
    end

    it "is valid with one choice" do
      subject.choices = "ja"
      expect(subject.choice_items).to have(1).item
      expect(subject.deserialized_choices).to have(1).item

      is_expected.to be_valid
    end
  end

  context "with single-choice answer" do
    subject { described_class.new(question: "Test?", choices: "ja") }

    it "knows that it only has one answer" do
      expect(subject.deserialized_choices).to be_one
    end

    it "may be required" do
      subject.required = true

      is_expected.to be_valid
    end

    it "may be optional" do
      subject.required = false

      is_expected.to be_valid
    end
  end

  describe "Event::Answer" do
    let(:question) { event_questions(:top_ov) }
    let(:choices) { question.choices.split(",") }

    context "answer= for array values (checkboxes)" do
      subject { question.reload.answers.build }

      before do
        question.update_attribute(:multiple_choices, true) # rubocop:disable Rails/SkipsModelValidations
        subject.answer = answer_param
        subject.valid?
      end

      context "valid array values (position + 1)" do
        let(:answer_param) { %w[1 2] }

        its(:answer) { is_expected.to eq "GA, Halbtax" }
        it { is_expected.to have(0).errors_on(:answer) }
      end

      context "values outside of array size" do
        let(:answer_param) { %w[4 5] }

        its(:answer) { is_expected.to be_nil }
      end

      context "resetting values" do
        subject { question.reload.answers.create(answer: "GA, Halbtax") }

        let(:answer_param) { ["0"] }

        its(:answer) { is_expected.to be_nil }
      end

      context "escaping of commas in values" do
        let(:answer_param) { %w[1 2] }

        before do
          question.choices = "Antwort\\u002C aber mit Komma, Antwort 2, Antwort 3"
          subject.answer = answer_param
          subject.valid?
        end

        its(:answer) { is_expected.to eql("Antwort, aber mit Komma, Antwort 2") }
        its(:escaped_answer) { is_expected.to eql("Antwort\\u002C aber mit Komma, Antwort 2") }
        it { is_expected.to have(0).errors_on(:answer) }
      end
    end

    context "answer= for string values (radiobuttons)" do
      it "should escape commas from answer" do
        question.choices = "Antwort\\u002C aber mit Komma, Antwort 2, Antwort 3"
        answer = question.answers.build
        answer.answer = "Antwort, aber mit Komma"
        answer.valid?

        expect(answer.answer).to eql("Antwort, aber mit Komma")
        expect(answer.escaped_answer).to eql("Antwort\\u002C aber mit Komma")
        expect(answer.errors_on(:answer).count).to eql(0)
      end
    end

    context "validates radio button answers against the choices" do
      let(:question) { Fabricate(:event_question, choices: "Ja,Nein", multiple_choices: false) }

      it "accepts a listed choice" do
        expect(question.answers.build(answer: "Nein")).to have(0).errors_on(:answer)
      end

      it "rejects a value that is not a listed choice" do
        answer = question.answers.build(answer: "Vielleicht")

        expect(answer).to have(1).errors_on(:answer)
      end

      it "accepts a blank answer" do
        expect(question.answers.build(answer: "")).to have(0).errors_on(:answer)
      end

      context "for stored answers" do
        let(:participation) { Fabricate(:event_participation, event: question.event) }
        let!(:answer) do
          participation.answers.find_or_initialize_by(question:).tap { _1.update!(answer: "Nein") }
        end

        before { question.update!(choices: "Ja,Vielleicht") }

        it "keeps an unchanged answer that is no longer a listed choice valid" do
          expect(answer.reload).to have(0).errors_on(:answer)
        end

        it "rejects changing the answer to a value that is not a listed choice" do
          answer.answer = "Unbekannt"

          expect(answer).to have(1).errors_on(:answer)
        end

        it "accepts changing the answer to a listed choice" do
          answer.answer = "Ja"

          expect(answer).to have(0).errors_on(:answer)
        end
      end
    end

    context "validates answers against the choices of the current locale" do
      context "for radio buttons" do
        let(:question) do
          Fabricate(:event_question, choices_de: "Ja,Nein", choices_fr: "Oui,Non", multiple_choices: false)
        end

        it "accepts a choice translated into the current locale" do
          I18n.with_locale(:fr) do
            expect(question.answers.build(answer: "Oui")).to have(0).errors_on(:answer)
          end
        end

        it "rejects a choice that is only translated into another locale" do
          I18n.with_locale(:fr) do
            expect(question.answers.build(answer: "Ja")).to have(1).errors_on(:answer)
          end
        end

        it "accepts a choice in the default locale when the current locale has no translation" do
          question.update!(choices_fr: "")

          I18n.with_locale(:fr) do
            expect(question.answers.build(answer: "Ja")).to have(0).errors_on(:answer)
          end
        end
      end
    end

    context "validates answers to single-answer questions correctly: " do
      describe "a non-required question" do
        let(:question) { Fabricate(:event_question, required: false, choices: "Ja") }

        subject(:no_answer_given) { build_answer("0") } # no choice

        subject(:yes_answer) { build_answer("1") }
        subject(:depends_answer) { build_answer("2") } # not a valid choice

        it "may be left unanswered" do
          expect(no_answer_given).to have(0).errors_on(:answer)
        end

        it "may be answered with the one option" do
          expect(yes_answer).to have(0).errors_on(:answer)
        end

        it "may not be answered with something else" do
          expect(depends_answer.answer).to be_nil
        end

        def build_answer(answer_index)
          question.answers.create(answer: [answer_index])
        end
      end
    end
  end
end
