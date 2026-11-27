# frozen_string_literal: true

#  Copyright (c) 2026, Berner Fachhochschule. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class EventRegistrationResource < ApplicationResource
  include NestedEndpointResource

  self.model = Event::ApiRegistration
  self.adapter = Graphiti::Adapters::Null
  self.type = :event_registrations
  nested_endpoint "events", "registrations", [:create]

  def self.person_attribute_type(attr)
    return :array if Person.reflect_on_association(attr)

    type = Person.type_for_attribute(attr).type
    Graphiti::Types.map.key?(type) ? type : :string
  end

  attribute :id, :uuid, writable: false, filterable: false

  person_attribute_types = Event.possible_contact_attrs
    .index_with { |attr| person_attribute_type(attr) }

  with_options readable: false, filterable: false, sortable: false do
    person_attribute_types.each { |attr, type| attribute attr, type }
    attribute :answers, :array
    attribute :privacy_policy_accepted, :boolean
  end

  attribute :registration_status, :string, writable: false, filterable: false, sortable: false,
    description: "One of: #{Event::ApiRegistration::Status::VALUES.join(", ")}"

  def build(model_class, _meta = nil)
    model_class.new(event: context.event,
      member_groups: current_ability.try(:token)&.permitted_groups)
  end

  def save(registration, _meta = nil)
    registration.save
    registration
  end

  def base_scope
    {}
  end

  private

  def authorize_create(_model)
    authorize!(:register_participations, context.event)
  end
end
