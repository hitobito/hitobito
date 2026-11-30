# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# The outcome is reported without revealing whether the person or registration existed before.
class Event::ApiRegistration
  include ActiveModel::Model

  class_attribute :notify_contact, default: true
  class_attribute :locate_duplicates, default: true

  attr_accessor :event, :answers, :privacy_policy_accepted,
    *Event.possible_contact_attrs
  attr_reader :id, :registration_status, :participation

  validate :assert_registration_possible
  validate :assert_applicant_valid
  validate :assert_answers_valid

  def self.human_attribute_name(attr, options = {})
    super(attr, options.merge(default: Person.human_attribute_name(attr, options)))
  end

  def save
    return false unless valid?

    Event::Participation.transaction do
      @participation = existing_participation || create_participation
      raise ActiveRecord::Rollback unless @participation
    end
    return add_unknown_error unless @participation

    enqueue_follow_up_jobs if @created
    @registration_status = reported_status
    @id = SecureRandom.uuid
    true
  end

  private

  # application_possible? includes the rules of wagons, e.g. a course state or event types
  # without applications.
  def assert_registration_possible
    return if registrable?

    if event.external_applications? && !event.places_or_waiting_list_available?
      errors.add(:base, :event_full)
    else
      errors.add(:base, :event_not_open)
    end
  end

  def assert_applicant_valid
    merge_errors_of(applicant) unless applicant.valid?
  end

  def assert_answers_valid
    merge_errors_of(answer_set) unless answer_set.valid?
  end

  def existing_participation
    return if applicant.new_person?

    event.participations.find_by(participant: applicant.person)
  end

  def create_participation
    return merge_errors_of(applicant) unless applicant.save

    participation = build_participation(applicant.person)
    answer_set.assign_to(participation, applicant.person.language)
    return copy_participation_errors(participation) unless participation.save

    @sign_up = Event::Registration::SignUp.new(participation)
    @place_assigned = @sign_up.assign_place
    @created = true
    participation
  end

  def add_unknown_error
    errors.add(:base, :invalid) if errors.empty?
    false
  end

  def enqueue_follow_up_jobs
    # Assigning a place already sends the confirmation.
    @sign_up.enqueue_confirmation unless @place_assigned
    @sign_up.enqueue_notification if notify_contact
    return unless applicant.new_person? && locate_duplicates

    Person::DuplicateLocatorJob.new(participation.person.id).enqueue!
  end

  # Reports for an existing registration what a new one would get, so it does not reveal it.
  def reported_status
    Status.new(@created ? participation : build_participation(applicant.person)).to_s
  end

  def registrable?
    event.external_applications? && event.application_possible? &&
      event.class.participant_types.any?
  end

  def applicant
    @applicant ||= Applicant.new(event, applicant_values,
      privacy_policy_accepted: privacy_policy_accepted)
  end

  def applicant_values
    Event.possible_contact_attrs.index_with { |attr| public_send(attr) }
  end

  def merge_errors_of(model)
    errors.merge!(model.errors)
    nil
  end

  def answer_set
    @answer_set ||= Answers.new(event, answers)
  end

  def build_participation(person)
    Event::Registration::SignUp.build_participation(event,
      event.class.participant_types.first.sti_name, participant: person).tap do |participation|
      participation.init_application
      participation.active = Event::Registration::SignUp.new(participation).active_by_default?
    end
  end

  def copy_participation_errors(participation)
    participation.errors.each do |error|
      if error.attribute.to_s.start_with?("answers")
        errors.add(:answers, error.type, message: error.message)
      else
        errors.add(:base, error.type, message: error.full_message)
      end
    end
    nil
  end
end
