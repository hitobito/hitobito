# frozen_string_literal: true

#  Copyright (c) 2024-2026, Grünliberale Partei Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class MailingLists::Subscribers
  attr_reader :people_scope

  delegate :id, :filter_chain, :subscriptions, :subscribable_for_configured?, :opt_in?, to: "@list"

  def initialize(mailing_list = MailingList.first, people_scope = Person.only_public_data)
    @list = mailing_list
    @people_scope = people_scope
  end

  def people
    scope.distinct
  end

  def scope
    return people_as_configured unless opt_in?

    people_as_configured.where(id: subscriptions.people.included.select("subscriber_id"))
  end

  def subscribed?(person)
    subscribed = people_as_configured.where(id: person.id).exists?
    return subscribed unless opt_in? && subscribable_for_configured?

    subscribed && subscriptions.where(subscriber: person).exists?
  end

  def people_as_configured(use_people_subscriptions: !(opt_in? && subscribable_for_configured?))
    filter_chain.filter(
      people_scope.not_minimized.merge(unfiltered_people_as_configured(use_people_subscriptions:))
    )
  end

  private

  # A person is subscribed if one of their active roles (or no role at all) satisfies the
  # conditions. Tag conditions of group subscriptions covering a role's group also restrict
  # event and person subscriptions.
  def unfiltered_people_as_configured(use_people_subscriptions:)
    people_scope
      .with(person_tag_ids: person_tag_ids)
      .with(group_subscriptions: group_subscriptions)
      .left_joins(roles: :group)
      .where(roles: {archived_at: [[nil], Time.zone.now..]})
      .where(subscribed_role_condition(use_people_subscriptions))
      .where.not(id: person_excluding_subscriptions.select(:subscriber_id))
  end

  def subscribed_role_condition(use_people_subscriptions)
    otherwise_subscribed = [event_subscribed_person_ids]
    otherwise_subscribed << included_person_ids if use_people_subscriptions
    otherwise_subscribed = otherwise_subscribed.map { |ids| "people.id IN (#{ids.to_sql})" }

    <<~SQL.squish
      roles.id IN (#{covered_role_ids.where("group_subscriptions.role_type = roles.type").to_sql})
      OR ((#{otherwise_subscribed.join(" OR ")})
        AND (roles.id IS NULL
          OR roles.id NOT IN (#{covered_role_ids(check_tags: false).to_sql})
          OR roles.id IN (#{covered_role_ids.to_sql})))
    SQL
  end

  # rubocop:disable Layout/LineLength
  def covered_role_ids(check_tags: true)
    roles = Role
      .joins(:group)
      .joins("INNER JOIN group_subscriptions ON groups.lft >= group_subscriptions.lft " \
             "AND groups.rgt <= group_subscriptions.rgt")
      .select(:id)
    return roles unless check_tags

    roles
      .joins("LEFT OUTER JOIN person_tag_ids ON roles.person_id = person_tag_ids.person_id")
      .where("array_length(including_tag_ids, 1) IS NULL OR including_tag_ids && person_tag_ids")
      .where("array_length(excluding_tag_ids, 1) IS NULL OR array_length(person_tag_ids, 1) IS NULL OR NOT(excluding_tag_ids && person_tag_ids)")
  end
  # rubocop:enable Layout/LineLength

  def event_subscribed_person_ids
    Event::Participation
      .where(active: true, participant_type: Person.sti_name)
      .where(event_id: event_subscriptions.select(:subscriber_id))
      .select(:participant_id)
  end

  def included_person_ids = person_including_subscriptions.select(:subscriber_id)

  def group_subscriptions = Subscription.groups
    .with(including_tags: subscription_tags(excluded: false))
    .with(excluding_tags: subscription_tags(excluded: true))
    .joins(:related_role_types)
    .where(mailing_list: id)
    .joins("INNER JOIN groups ON groups.id = subscriptions.subscriber_id")
    .joins("LEFT OUTER JOIN excluding_tags ON excluding_tags.subscription_id = subscriptions.id")
    .joins("LEFT OUTER JOIN including_tags ON including_tags.subscription_id = subscriptions.id")
    # rubocop:todo Layout/LineLength
    .select("groups.lft, groups.rgt, related_role_types.role_type, excluding_tags.tag_ids AS excluding_tag_ids, including_tags.tag_ids as including_tag_ids")
  # rubocop:enable Layout/LineLength

  def subscription_tags(excluded:)
    SubscriptionTag
      .select("subscription_id, array_agg(tag_id) AS tag_ids")
      .where(excluded:)
      .group(:subscription_id)
  end

  def person_tag_ids
    ActsAsTaggableOn::Tagging
      .select("taggable_id as person_id, array_agg(tag_id) as person_tag_ids")
      .where(taggable_type: "Person")
      .group(:taggable_id)
  end

  def event_subscriptions = Subscription.events.where(mailing_list_id: id)

  def person_including_subscriptions = Subscription.people.included.where(mailing_list_id: id)

  def person_excluding_subscriptions = Subscription.people.excluded.where(mailing_list_id: id)
end
