# frozen_string_literal: true

#  Copyright (c) 2024-2026, Schweizer Alpen-Club. This file is part of
#  hitobito_sac_cas and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class Event::ParticipationResource < ApplicationResource
  primary_endpoint "event_participations", [:index, :show]

  self.readable_class = JsonApi::EventParticipationReadables
  self.acceptable_scopes += %w[event_participations]

  self.type = :event_participations

  with_options writable: false, filterable: false, sortable: false do
    attribute :event_id, :integer, filterable: true
    attribute :participant_id, :integer, filterable: true
    attribute :participant_type, :string, filterable: true
    attribute :application_id, :integer
    attribute :active, :boolean
    attribute :qualified, :boolean
    attribute :additional_information, :string
    attribute :created_at, :datetime
    attribute :updated_at, :datetime
  end

  filter :active, :string, single: true, only: [:eq], allow: %w[true false all] do
    eq do |scope, value|
      case value
      when "true" then scope.active
      when "false" then scope.pending
      else scope
      end
    end
  end

  default_filter :active do |scope|
    scope.active
  end

  belongs_to :event
  polymorphic_belongs_to :participant do
    group_by(:participant_type) do
      on(:Person).belongs_to :person, resource: PersonResource,
        base_scope: ::Person.all # hitobito/hitobito_pbs#466
      on(:"Event::Guest")
    end
  end
  has_many :roles

  def base_scope
    super.list
  end
end
