# frozen_string_literal: true

#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# == Schema Information
#
# Table name: event_questions
#
#  id                :integer          not null, primary key
#  admin             :boolean          default(FALSE), not null
#  choices           :text
#  multiple_choices  :boolean          default(FALSE), not null
#  question          :text
#  required          :boolean          default(FALSE), not null
#  sensitive         :boolean          default(TRUE), not null
#  type              :string           not null
#  created_at        :datetime
#  updated_at        :datetime
#  event_id          :integer
#  event_question_id :integer          not null
#  template_id       :integer
#
# Indexes
#
#  index_event_questions_on_event_id  (event_id)
#
class Event::Question < ActiveRecord::Base
  has_paper_trail meta: {main_id: ->(q) { q.event_id },
                         main_type: Event.sti_name}

  class_attribute :template_editable
  self.template_editable = true

  include Globalized

  # To prevent issues of having paper trail versions when we don't want/need them, we add all
  # translated attributes to the skip list and create own paper trail versions on the
  # translation classes
  # Resync paper trail skip options after another translated attribute
  # may have been added to a wagon
  def self.translates(...)
    super

    paper_trail_options[:skip] |= (translated_attribute_names.map(&:to_s) +
                                    globalize_attribute_names.map(&:to_s))
  end

  translates :question, :choices

  translation_class.class_eval do
    has_paper_trail meta: {
      main_id: ->(t) { t.globalized_model.event_id },
      main_type: Event.sti_name
    }

    # This is used to display in log what language record actually changed. Currently those
    # values are just the strings from settings.yml, so the log does not display translated
    # language names
    def to_s
      locale.to_s
    end
  end

  include I18nEnums

  self.list_alphabetically = false
  class_attribute :default_sort_alphabetically,
    default: Settings.event.questions.default_sort_alphabetically

  belongs_to :event

  has_many :answers, dependent: :destroy
  has_many :question_visibilities, class_name: "Event::QuestionVisibility",
    dependent: :destroy, inverse_of: :question
  has_one :question_template, class_name: "Event::QuestionTemplate", inverse_of: :question,
    dependent: nil

  attribute :type, default: -> { Event::Question::Default.sti_name }
  attr_accessor :skip_add_answer_to_participations

  attr_readonly :template_id

  validates_by_schema

  # validate question presence for admin/non-admin questions separately
  # so we can have different error messages
  validates :question, presence: {message: :admin_blank}, if: :admin?
  validates :question, presence: {message: :application_blank}, unless: :admin?

  before_create :copy_attributes_for_derived_question, if: :template_id
  after_create :add_answer_to_participations

  scope :global, -> { where(event_id: nil) }
  scope :application, -> { where(admin: false) }
  scope :admin, -> { where(admin: true) }

  def self.default_list_order
    return [:position, :id] unless default_sort_alphabetically

    [:position, "#{translations_table_name}.question", :id]
  end

  def required_attrs
    [
      # needed for the required attribute mark in forms
      # as the relevant validation is conditional
      :question
    ]
  end

  def label
    # use safe navigation so not to break records missing the
    # question text created before validation was added
    question&.truncate(30)
  end

  def to_s
    question
  end

  def derived?
    template_id.present?
  end

  def global?
    event.blank?
  end

  def visible_role_types
    @visible_role_types ||= if new_record? && question_visibilities.none?
      default_visible_role_types
    else
      question_visibilities.reject(&:marked_for_destruction?).collect(&:role_type)
    end
  end

  def visible_role_types=(role_types)
    @visible_role_types = Array(role_types).compact_blank
    self.question_visibilities = @visible_role_types.collect do |role_type|
      Event::QuestionVisibility.new(role_type: role_type)
    end
  end

  def selectable_role_types
    Event::QuestionVisibility.selectable_role_types_for(
      event: event || question_template&.event_class, admin: admin?
    )
  end

  def visible_to?(role_classes, full_access: false)
    return true if full_access || role_classes.any?(&:participations_full?)

    (role_classes.collect(&:sti_name) & visible_role_types).any?
  end

  def validate_answer(_answer)
  end

  def before_validate_answer(_answer)
  end

  def deserialized_choices
    # Adds the locale to the choice items grouped by choice
    # Example: [["Ja", "Yes"], ["Nein", "No"]]
    # -> [{de: "Ja", en: "Yes"}, {de: "Nein", en: "No"}]
    choice_items_by_choice_with_locales = choice_items_by_choice.map do |choice_translations|
      Globalized.languages.zip(choice_translations).to_h
    end

    choice_items_by_choice_with_locales.map do |choice_translations|
      Choice.new(choice_translations)
    end
  end

  # Serializes the choices by grouping them by translation and then saving them as
  # comma separated string.
  # Commas in the actual text of the choices are escaped before saving to not mess
  # with the deserialization.
  # Choices where all translations are empty are ignored.
  #
  # Example:
  # { choices_attributes:
  #   { 1: { choice: "Ja", choice_en: "Yes" }, 2: { choice: "Nein", choice_en: "No" } }
  # }
  # -> choices: "Ja,Nein"
  # -> choices_en: "Yes,No"
  def choices_attributes=(attributes)
    attributes.filter! { |_, v| [1, "1", true, "true"].exclude?(v.delete("_destroy")) }
    choice_items_by_translation =
      attributes.values.map(&:values).filter { |v| v.any?(&:present?) }.transpose

    languages = [I18n.locale] + Globalized.additional_languages
    languages.zip(choice_items_by_translation).each do |lang, choices|
      send(:"choices_#{lang}=", escaped_choices_string(choices))
    end
  end

  def self.reflect_on_all_associations(*args)
    return super if args.any?

    super + [Choice::Reflection.new]
  end

  def self.reflect_on_association(association)
    return super unless association == :choices

    Choice::Reflection.new
  end

  private

  def default_visible_role_types
    []
  end

  def add_answer_to_participations
    return if event.blank? || skip_add_answer_to_participations

    event.participations.find_each do |participation|
      existing_answer = participation.answers.find { _1.question.id == id }

      if existing_answer
        existing_answer.update(question: self)
      else
        participation.answers << answers.new
      end
    end
  end

  def copy_attributes_for_derived_question
    template_question = Event::QuestionTemplate.find(template_id).question

    self.type = template_question.type

    [:question, :choices].each do |attribute|
      template_translations = template_question.globalize_locales
        .map { [_1.to_s, nil] }
        .to_h
        .merge(template_question.send(:"#{attribute}_translations"))
      send(:"#{attribute}_translations=", template_translations)
    end
  end

  # Regroups the choice items to be grouped by choice instead of by translation.
  # If there is not the same amount of choices in all languages they are filled up
  # with empty strings.
  # Example: [["Ja", "Nein"], ["Yes", "No"]]
  # -> [["Ja", "Yes"], ["Nein", "No"]]
  def choice_items_by_choice
    choice_items_by_translation = Globalized.languages.map do |lang|
      choices_in_lang = send(:"choices_#{lang}")
      unescaped_choices(choices_in_lang)
    end

    normalize_2d_array(choice_items_by_translation).transpose
  end

  # Normalizes an array of subarrays to make all subarrays the size of the
  # biggest subarray so transposing is possible.
  def normalize_2d_array(array)
    max_subarray_length = array.max_by(&:length).length
    array.map do |sub_array|
      next Array.new(max_subarray_length, "") if sub_array.empty?

      sub_array.in_groups_of(max_subarray_length, "").flatten
    end
  end

  # Escapes all commas in the choices before joining them by comma. The escaping is done so
  # choices can include commas in the text without breaking the serialization and deserialization.
  def escaped_choices_string(choices)
    choices.to_a.collect { |choice| choice.gsub(",", Choice::ESCAPED_SEPARATOR) }.join(",")
  end

  # Splits the comma separated choices by comma and then unescapes all commas in the
  # actual text of the choices. These are escaped from the user input before saving
  # so we can deserialize the choices correctly.
  def unescaped_choices(choices)
    choices.to_s.split(",", -1).collect do |choice|
      choice.gsub(Choice::ESCAPED_SEPARATOR, ",").strip
    end
  end
end
