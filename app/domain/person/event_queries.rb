#  Copyright (c) 2012-2015, Pfadibewegung Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class Person::EventQueries
  attr_reader :person

  def initialize(person)
    @person = person
  end

  def pending_applications
    person.event_applications
      .merge(Event::Participation.pending)
      .merge(Event::Participation.upcoming)
      .joins(event: :dates)
      .includes(event: [:groups])
      .group("event_applications.id")
      .select("event_applications.*, MIN(event_dates.start_at) AS first_start_at")
      .order("first_start_at")
      .tap do |applications|
      Event::PreloadAllDates.for(applications.collect(&:event))
    end
  end

  def unordered_upcoming_events
    person
      .events
      .upcoming
      .merge(Event::Participation.active)
      .merge(Event::Participation.upcoming)
      .distinct_on(:id)
      .includes(:groups)
      .select("events.*", "event_dates.start_at")
      .preload_all_dates
  end

  def upcoming_events
    # unscoped: the inner query (built from person.events) already excludes
    # templates on its own; re-applying Event's default_scope out here would
    # add a WHERE clause referencing "events", but the outer query's FROM is
    # the aliased subquery, not that table.
    Event.unscoped.select("*").from(
      unordered_upcoming_events
    ).order(:start_at)
  end

  def alltime_participations
    preload_details_and_order_by_start(
      person.event_participations.active.joins(event: :dates), :desc
    )
  end

  def upcoming_participations
    preload_details_and_order_by_start(
      person.event_participations.active.merge(Event::Participation.upcoming)
    )
  end

  def upcoming_manageds_participations
    preload_details_and_order_by_start(
      Event::Participation
        .where(participant: person.manageds)
        .active
        .merge(Event::Participation.upcoming)
    ).preload(:participant)
  end

  private

  def preload_details_and_order_by_start(participations, direction = :asc)
    Event::Participation.select("*").from(
      participations
        .select("event_participations.*", "event_dates.start_at")
        .distinct_on(:id)
        .order(:id, "event_dates.start_at")
    ).order(start_at: direction).preload(:roles, event: [:translations, :dates, :groups])
  end
end
