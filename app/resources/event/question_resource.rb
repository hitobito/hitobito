# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class Event::QuestionResource < ApplicationResource
  self.type = :event_questions

  with_options writable: false, filterable: false, sortable: false do
    attribute :event_id, :integer, filterable: true
    attribute :question, :string
    attribute :choices, :array_of_strings do
      @object.deserialized_choices.map(&:choice)
    end
    attribute :multiple_choices, :boolean
    attribute :required, :boolean
    attribute :position, :integer
  end

  belongs_to :event

  # Included questions are not returned in list order, so the position tells it.
  def base_scope
    questions = Event::Question.application.list
    questions.select(position_column(questions))
  end

  private

  def position_column(questions)
    order = questions.order_values.map { |value| value.try(:to_sql) || value }
    "ROW_NUMBER() OVER (PARTITION BY event_questions.event_id ORDER BY #{order.join(", ")}) " \
      "AS position"
  end
end
