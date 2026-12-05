# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# Creates a person without an account who signs up for an event with external applications,
# after the caller validated the contact data.
class Event::Registration::PersonCreator
  extend ActiveModel::Callbacks

  define_model_callbacks :create

  attr_reader :event, :group, :person

  def initialize(event:, group:, person:, privacy_policy_accepted:)
    @event = event
    @group = group
    @person = person
    @privacy_policy_accepted = privacy_policy_accepted
  end

  def save
    return false unless privacy_policy_accepted?

    person.privacy_policy_accepted = true if privacy_policy_finder.acceptance_needed?
    Person.transaction { run_callbacks(:create) { person.save } }
  end

  private

  def privacy_policy_accepted?
    privacy_policy_finder.accepted?(@privacy_policy_accepted)
  end

  def privacy_policy_finder
    @privacy_policy_finder ||= Group::PrivacyPolicyFinder.for(group: group, person: person)
  end
end
