# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class Event::ContactRequirements
  include ActiveModel::Validations

  attr_reader :event, :person, :required_attrs

  validate :assert_required_attrs_given

  def self.human_attribute_name(attr, options = {})
    Person.human_attribute_name(attr, options)
  end

  def self.required_attrs(event)
    event.required_contact_attrs.map(&:to_sym) + event.class.mandatory_contact_attrs
  end

  def initialize(event, person, required_attrs: self.class.required_attrs(event))
    @event = event
    @person = person
    @required_attrs = required_attrs
  end

  # Used by Rails to build error messages.
  def read_attribute_for_validation(attr)
    person.public_send(attr) if person.respond_to?(attr)
  end

  private

  def assert_required_attrs_given
    required_attrs.uniq.each do |attr|
      errors.add(attr, :blank) unless given?(attr)
    end
  end

  # Attributes the person does not have count as missing. Contact accounts like phone numbers
  # count if one is kept and has a value; false counts as given, as it is a choice made.
  def given?(attr)
    return false unless person.respond_to?(attr)

    value = person.public_send(attr)
    case value
    when ActiveRecord::Associations::CollectionProxy
      value.reject(&:marked_for_destruction?).any? { |account| account.value.present? }
    else
      value == false || value.present?
    end
  end
end
