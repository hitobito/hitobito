# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# The person registering for an event via API. An existing person is matched by email only;
# only the updatable attributes are taken over. Validation must not reveal whether a person exists.
class Event::ApiRegistration::Applicant
  include ActiveModel::Validations

  # Not reported: taken would reveal an existing person, name_missing repeats a blank name.
  IGNORED_PERSON_ERRORS = %i[taken name_missing].freeze

  class_attribute :updatable_attributes, default: []

  attr_reader :event, :values

  # Validates the submitted values like a sign-up in the web, also for an existing person.
  validate :assert_phone_numbers_valid
  validate :assert_contact_attributes_valid
  validate :assert_privacy_policy_accepted

  def initialize(event, values, privacy_policy_accepted: nil)
    @event = event
    @values = normalized_person_values(values)
    @privacy_policy_accepted = privacy_policy_accepted
    @existing_person = Person.find_by(email: @values[:email].downcase) if @values[:email]
  end

  def person
    @existing_person || submitted_person
  end

  def new_person?
    @existing_person.nil?
  end

  def save
    saved = new_person? ? create_person : update_person
    add_person_errors(person) unless saved
    saved
  end

  # Used by Rails to build error messages.
  def read_attribute_for_validation(attr)
    values[attr]
  end

  private

  def normalized_person_values(values)
    values.to_h.symbolize_keys.slice(*event.contact_attribute_keys)
      .transform_values { |value| value.is_a?(String) ? value.strip : value }
      .compact_blank
  end

  def submitted_person
    @submitted_person ||= Person.new(values.except(:phone_numbers)
      .with_defaults(language: I18n.locale.to_s)).tap do |person|
      number = submitted_phone_numbers&.first
      person.phone_numbers.build(number:, category: Event::Guest.phone_number_category) if number
    end
  end

  def assert_phone_numbers_valid
    return if values[:phone_numbers].nil?
    return errors.add(:phone_numbers, :invalid) unless submitted_phone_numbers

    errors.add(:phone_numbers, :only_one) if submitted_phone_numbers.size > 1
  end

  def assert_contact_attributes_valid
    requirements = Event::ContactRequirements.new(event, submitted_person)
    errors.merge!(requirements.errors) unless requirements.valid?
    add_person_errors(submitted_person) unless submitted_person.valid?
  end

  def assert_privacy_policy_accepted
    return if privacy_policy_finder.accepted?(@privacy_policy_accepted)

    errors.add(:privacy_policy_accepted, :accepted)
  end

  def create_person
    Event::Registration::PersonCreator.new(event:, group: event.groups.first,
      person: submitted_person, privacy_policy_accepted: @privacy_policy_accepted).save
  end

  # Unchanged people are not saved, as saving validates data the registration did not touch.
  def update_person
    person.assign_attributes(updates)
    !person.changed? || person.save
  end

  def add_person_errors(person)
    person.errors.each do |error|
      next if IGNORED_PERSON_ERRORS.include?(error.type)

      errors.import(error, attribute: api_attribute(error.attribute))
    end
  end

  # The numbers, if the phone numbers are objects with nothing but a number.
  def submitted_phone_numbers
    entries = values[:phone_numbers]
    numbers = entries.map { |entry| number_of(entry) } if entries.is_a?(Array)
    numbers unless numbers.nil? || numbers.include?(nil)
  end

  def number_of(entry)
    entry = entry.stringify_keys if entry.is_a?(Hash)
    number = entry["number"] if entry.is_a?(Hash) && entry.keys == ["number"]
    number if number.is_a?(String)
  end

  def privacy_policy_finder
    @privacy_policy_finder ||= Group::PrivacyPolicyFinder.for(group: event.groups.first)
  end

  # Phone numbers are not overwritten, as a person may have several of them.
  def updates
    values.slice(*updatable_attributes).except(:phone_numbers).tap do |updates|
      updates[:privacy_policy_accepted] = true if privacy_policy_acceptance_missing?
    end
  end

  def privacy_policy_acceptance_missing?
    privacy_policy_finder.acceptance_needed? && !person.privacy_policy_accepted?
  end

  def api_attribute(attribute)
    return :phone_numbers if attribute.to_s.start_with?("phone_numbers")

    Event.possible_contact_attrs.include?(attribute) ? attribute : :base
  end
end
