# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# The person registering for an event via API. An existing person is matched by email only;
# only the updatable attributes are taken over.
class Event::ApiRegistration::Applicant
  include ActiveModel::Validations

  # Not reported: an existing email is matched instead, name_missing repeats a blank name.
  IGNORED_PERSON_ERRORS = %i[taken name_missing].freeze

  PHONE_NUMBER_KEYS = %w[number category_key].freeze

  class_attribute :updatable_attributes, default: []

  attr_reader :event, :values, :member_groups

  validate :assert_existing_person_registrable
  # Validates the submitted values like a sign-up in the web, also for an existing person.
  validate :assert_phone_numbers_valid
  validate :assert_contact_attributes_valid
  validate :assert_privacy_policy_accepted

  # Existing people may only be registered if they are members of member_groups or have no
  # active role at all.
  def initialize(event, values, privacy_policy_accepted: nil, member_groups: Group.none)
    @event = event
    @member_groups = member_groups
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

  def assert_existing_person_registrable
    return if new_person?

    roles = @existing_person.roles
    return if roles.none? || roles.exists?(group_id: member_groups)

    errors.add(:email, :not_registrable)
  end

  def submitted_person
    @submitted_person ||= Person.new(values.except(:phone_numbers)
      .with_defaults(language: I18n.locale.to_s)).tap do |person|
      submitted_phone_numbers&.each do |number, category_key|
        person.phone_numbers.build(number:, category: phone_number_category(category_key))
      end
    end
  end

  # Without a key, the number is a mobile number.
  def phone_number_category(key)
    key ? phone_number_categories[key] : mobile_category
  end

  def mobile_category
    return @mobile_category if defined?(@mobile_category)

    @mobile_category = PhoneNumber.mobile_category_for(Person)
  end

  def phone_number_categories
    @phone_number_categories ||= ContactAccountCategory
      .where(contact_account_type: PhoneNumber.sti_name, contactable_type: Person.sti_name)
      .index_by(&:key)
  end

  def assert_phone_numbers_valid
    return if values[:phone_numbers].nil?
    return errors.add(:phone_numbers, :invalid) unless submitted_phone_numbers

    assert_phone_number_categories_exist(submitted_phone_numbers.map(&:last))
  end

  def assert_phone_number_categories_exist(keys)
    unknown_key = (keys.compact - phone_number_categories.keys).first
    errors.add(:phone_numbers, :unknown_category, category_key: unknown_key) if unknown_key
    errors.add(:phone_numbers, :category_required) if keys.include?(nil) && !mobile_category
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
      next if IGNORED_PERSON_ERRORS.include?(error.type) || phone_category_missing?(error)

      errors.import(error, attribute: api_attribute(error.attribute))
    end
  end

  # Reported by assert_phone_numbers_valid already.
  def phone_category_missing?(error)
    error.attribute == :"phone_numbers.category" && error.type == :blank
  end

  # Pairs of number and category key, if the phone numbers are objects with a number and
  # an optional category key.
  def submitted_phone_numbers
    entries = values[:phone_numbers]
    numbers = entries.map { |entry| number_and_category_key_of(entry) } if entries.is_a?(Array)
    numbers unless numbers.nil? || numbers.include?(nil)
  end

  def number_and_category_key_of(entry)
    return unless entry.is_a?(Hash)

    entry = entry.stringify_keys
    return unless (entry.keys - PHONE_NUMBER_KEYS).empty?

    number, key = entry.values_at(*PHONE_NUMBER_KEYS)
    [number, key.presence] if number.is_a?(String) && (key.nil? || key.is_a?(String))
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
