# frozen_string_literal: true

#  Copyright (c) 2012-2021, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class Event::Question::Default < Event::Question
  def choice_items
    deserialized_choices.map(&:choice)
  end

  def with_choices?
    deserialized_choices.present?
  end

  def with_checkboxes?
    multiple_choices? || deserialized_choices.one?
  end

  def with_radio_buttons?
    with_choices? && !with_checkboxes?
  end

  def translation_class
    # ensures globalize works with STI
    Event::Question::Translation
  end

  def validate_answer(answer)
    # still allow answer to be nil because otherwise participations could not
    # be created without answering all questions (required to create roles for other people)
    return unless with_radio_buttons? && answer.will_save_change_to_answer?
    return if answer.answer.blank?

    answer.errors.add(:answer, :inclusion) unless choice_items.include?(answer.answer)
  end

  # Override to handle array values submitted from checkboxes and escape commas in multiple
  # choice and single choice questions but not in free text questions.
  # The escaping is necessary because we serialize and deserialize multiple choice
  # questions as comma separated string. The escaping allows the usage of commas (the separator)
  # in the answers and therefore also in the questions themselves.
  def before_validate_answer(answer) # rubocop:todo Metrics/CyclomaticComplexity
    raw_answer = answer.raw_answer.presence || answer.answer
    if with_choices? && with_checkboxes? && raw_answer.is_a?(Array)
      # have submit index + 1 and handle reset via index 0
      index_array = raw_answer.map { |i| i.to_i - 1 }
      answer.answer = valid_index_based_values(index_array, 0...deserialized_choices.size) || nil
    elsif with_radio_buttons? && raw_answer.is_a?(String)
      answer.answer = raw_answer.gsub(",", Choice::ESCAPED_SEPARATOR)
    end
  end

  def valid_index_based_values(index_array, valid_range)
    indexes = index_array.map do |index|
      if valid_range.include?(index)
        choice_items[index]
      end
    end.compact

    indexes.present? ? indexes.map { |i| i.gsub(",", Choice::ESCAPED_SEPARATOR) }.join(", ") : nil
  end
end
