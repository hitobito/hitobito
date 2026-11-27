# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class Event::ApiRegistration::Answers
  include ActiveModel::Validations

  attr_reader :event, :answers

  validate :assert_questions_known
  validate :assert_values_valid
  validate :assert_answers_valid, unless: -> { errors.any? }

  def initialize(event, submitted)
    @event = event
    @answers = Array.wrap(submitted).map { |entry| entry.respond_to?(:to_h) ? entry.to_h : {} }
  end

  # Choices are matched in the current locale and stored in the given one.
  def assign_to(participation, locale)
    participation.enforce_required_answers = true
    participation.init_answers
    values = resolved_values
    I18n.with_locale(locale) do
      values.each do |question, value|
        answer = participation.answers.find { |a| a.question_id == question.id }
        answer.answer = answer_value(question, value)
      end
    end
  end

  private

  def assert_questions_known
    question_ids = answers.map { |entry| entry.with_indifferent_access[:question_id] }
    question_ids.uniq.each do |id|
      if questions_by_id.exclude?(id.to_s)
        errors.add(:answers, :unknown_question, question_id: id)
      elsif question_ids.count(id) > 1
        errors.add(:answers, :duplicate_question, question_id: id)
      end
    end
  end

  def assert_values_valid
    resolved_values.each do |question, value|
      next if valid_value?(question, value)

      errors.add(:answers, :invalid_answer, question: question.question)
    end
  end

  def assert_answers_valid
    participation = Event::Participation.new(event:)
    assign_to(participation, I18n.locale)
    participation.answers.each do |answer|
      answer.validate
      answer.errors.where(:answer).each do |error|
        type = (error.type == :blank) ? :required : :invalid_answer
        errors.add(:answers, type, question: answer.question.question)
      end
    end
  end

  # Choice questions get the positions of the chosen texts, nil if any of them is invalid.
  def resolved_values
    @resolved_values ||= values_by_question.to_h do |question, value|
      [question, question.choices? ? choice_positions(question, value) : value]
    end
  end

  def values_by_question
    @values_by_question ||= answers.each_with_object({}) do |entry, memo|
      entry = entry.with_indifferent_access
      question = questions_by_id[entry[:question_id].to_s]
      memo[question] = entry[:answer] if question
    end
  end

  def choice_positions(question, value)
    texts = question.with_checkboxes? ? Array.wrap(value) : [value]
    return unless texts.all?(String)

    positions = texts.map { |text| question.choice_items.index(text.strip) }
    positions unless positions.include?(nil) || positions.uniq.size < positions.size
  end

  # Choices are given like the web form submits them: the choice text for radio buttons,
  # positions starting at 1 for checkboxes.
  def answer_value(question, value)
    return value unless question.choices?

    if question.with_checkboxes?
      value.map { |position| (position + 1).to_s }.presence
    else
      question.choice_items[value.first]
    end
  end

  def questions_by_id
    @questions_by_id ||= event.questions.application.includes(:translations)
      .index_by { |question| question.id.to_s }
  end

  def valid_value?(question, value)
    question.choices? ? !value.nil? : value.is_a?(String)
  end
end
