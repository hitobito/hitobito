# frozen_string_literal: true

#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.
# An event is any single or multi-day event that has participants and a
# leader-team. This could be anything from an internal team-meeting to a
# externally available information event for interested people.
#
# The same event may be attached to multiple groups of the same kind.

# == Schema Information
#
# Table name: events
#
#  id                               :integer          not null, primary key
#  applicant_count                  :integer          default(0)
#  application_closing_at           :date
#  application_conditions           :text
#  application_opening_at           :date
#  applications_cancelable          :boolean          default(FALSE), not null
#  automatic_assignment             :boolean          default(FALSE), not null
#  cost                             :string
#  description                      :text
#  display_booking_info             :boolean          default(TRUE), not null
#  external_applications            :boolean          default(FALSE)
#  globally_visible                 :boolean
#  guest_limit                      :integer          default(0), not null
#  hidden_contact_attrs             :text
#  inherit                          :boolean          default(FALSE), not null
#  location                         :text
#  maximum_participants             :integer
#  minimum_participants             :integer
#  motto                            :string
#  name                             :string
#  notify_contact_on_participations :boolean          default(FALSE), not null
#  number                           :string
#  participant_count                :integer          default(0)
#  participations_visible           :boolean          default(FALSE), not null
#  priorization                     :boolean          default(FALSE), not null
#  required_contact_attrs           :text
#  requires_approval                :boolean          default(FALSE), not null
#  shared_access_token              :string
#  signature                        :boolean
#  signature_confirmation           :boolean
#  signature_confirmation_text      :string
#  state                            :string(60)
#  teamer_count                     :integer          default(0)
#  template                         :boolean          default(FALSE), not null
#  training_days                    :decimal(5, 2)
#  type                             :string
#  visible_contact_attributes       :string           default(["name", "address", "phone_number", "email", "social_account"])
#  waiting_list                     :boolean          default(TRUE), not null
#  created_at                       :datetime
#  updated_at                       :datetime
#  application_contact_id           :integer
#  contact_id                       :integer
#  creator_id                       :integer
#  kind_id                          :integer
#  updater_id                       :integer
#
# Indexes
#
#  index_events_on_kind_id              (kind_id)
#  index_events_on_shared_access_token  (shared_access_token)
#
class Event < ActiveRecord::Base # rubocop:disable Metrics/ClassLength
  # This statement is required because these classes would not be loaded correctly otherwise.
  # The price we pay for using classes as namespace.
  require_dependency "event/date"
  require_dependency "event/role"
  require_dependency "event/restricted_role"
  require_dependency "event/application_decorator"
  require_dependency "event/role_decorator"
  require_dependency "event/role_ability"

  ALLOWED_VISIBLE_CONTACT_ATTRIBUTES = %w[
    picture
    name
    address
    phone_number
    email
    social_account
  ].freeze

  SEARCHABLE_ATTRS = [:number, {event_translations: [:name], groups: [:name]}]

  include Event::Participatable
  include Event::ContactAttrs
  include FullTextSearchable
  include Globalized
  include UsedAttributes

  ### CLASS ATTRIBUTES

  class_attribute :used_attributes,
    :role_types,
    :supports_applications,
    :possible_states,
    :kind_class,
    :supports_invitations,
    :uses_form_tabs,
    :filterable_attrs,
    :allow_multiple_dates,
    :manually_sendable_participant_mails,
    :manually_sendable_leader_mails

  # All attributes actually used (and mass-assignable) by the respective STI type.
  self.used_attributes = [:name, :motto, :cost, :maximum_participants, :contact_id,
    :description, :location, :application_opening_at,
    :application_closing_at, :application_conditions,
    :external_applications, :applications_cancelable,
    :signature, :signature_confirmation, :signature_confirmation_text,
    :required_contact_attrs, :hidden_contact_attrs,
    :participations_visible, :globally_visible,
    :minimum_participants, :guest_limit]

  # All participation roles that exist for this event
  # Customize in wagons using .register_role_type / .disable_role_type
  self.role_types = [Event::Role::Leader,
    Event::Role::AssistantLeader,
    Event::Role::Cook,
    Event::Role::Helper,
    Event::Role::Treasurer,
    Event::Role::Speaker,
    Event::Role::Participant]

  # Are Event::Applications possible for this event type
  self.supports_applications = false

  # List of possible values for the state attribute.
  self.possible_states = []

  # The class used for the kind_id
  self.kind_class = nil

  # Are Event::Invitations possible for this event type
  self.supports_invitations = true

  self.uses_form_tabs = true

  self.filterable_attrs = [:name, :description, :location,
    :application_opening_at, :application_closing_at]

  # Are multiple dates possible for this event type
  self.allow_multiple_dates = true

  self.manually_sendable_participant_mails = [
    Event::ParticipationMailer::CONTENT_CONFIRMATION
  ].freeze
  self.manually_sendable_leader_mails = manually_sendable_participant_mails

  ### PLUGINS

  acts_as_taggable

  model_stamper
  stampable stamper_class_name: :person, deleter: false

  has_paper_trail meta: {main_id: ->(e) { e.id },
                         main_type: sti_name},
    skip: [:id, :shared_access_token, :applicant_count, :participant_count,
      :teamer_count, :updated_at, :updater_id, :type]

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

  translates :name, :application_conditions, :signature_confirmation_text

  translates_rich_text :description

  translation_class.class_eval do
    has_paper_trail meta: {
      main_id: ->(t) { t.event_id },
      main_type: Event.sti_name
    }

    def paper_trail_rich_text_meta
      {main_id: event_id, main_type: Event.sti_name, item_label: globalized_model.to_s}
    end

    # This is used to display in log what language record actually changed. Currently those
    # values are just the strings from settings.yml, so the log does not display translated
    # language names
    def to_s
      locale.to_s
    end
  end

  # Set static translations class to be used for all event types
  class_attribute :translation_class, default: Event::Translation

  ### SERIALIZED ATTRIBUTES

  serialize :visible_contact_attributes, type: Array, coder: NilArrayCoder
  serialize :required_contact_attrs, type: Array, coder: NilArrayCoder
  serialize :hidden_contact_attrs, type: Array, coder: NilArrayCoder

  ### ASSOCIATIONS

  # Autosave would change updated_at and updater on the group when creating an event.
  has_and_belongs_to_many :groups, autosave: false, validate: false

  belongs_to :kind
  belongs_to :contact, class_name: "Person"
  attr_accessor :contact_details

  has_many :attachments, dependent: :destroy

  has_many :dates, -> { order(:start_at) }, dependent: :destroy, validate: true, inverse_of: :event
  has_many :questions, dependent: :destroy, validate: true

  has_many :application_questions, -> { where(admin: false).list },
    class_name: "Event::Question", inverse_of: :event
  has_many :admin_questions, -> { where(admin: true).list },
    class_name: "Event::Question", inverse_of: :event

  has_many :invitations, dependent: :destroy

  has_many :participations, dependent: :destroy
  has_many :people, through: :participations, source: :participant, source_type: Person.sti_name

  has_many :subscriptions, as: :subscriber, dependent: :destroy

  has_many :messages, dependent: :nullify

  has_many :person_add_requests,
    foreign_key: :body_id,
    inverse_of: :body,
    class_name: "Person::AddRequest::Event",
    dependent: :destroy

  ### VALIDATIONS

  # canceled_reason is used as enum in hitobito_sac_cas.
  # validates_by_schema cannot be overridden inside a wagon
  # because of the loading order, so it must be excluded in the core instead
  validates_by_schema except: [:canceled_reason]
  # name is a translated attribute and thus needs to be validated explicitly
  validates :name, presence: true
  validates :dates, presence: {message: :must_exist}, unless: :template?
  validates :contact, permission: :show_full, allow_blank: true, if: :contact_id_changed?
  validates :group_ids, presence: {message: :must_exist}
  validates :application_opening_at, :application_closing_at,
    timeliness: {type: :date, allow_blank: true, before: ::Date.new(9999, 12, 31)}
  validates :description, :location, :application_conditions,
    length: {allow_nil: true, maximum: 2**16 - 1}
  validates :description, no_attachments: true
  validates :guest_limit, numericality: {only_integer: true, greater_than_or_equal_to: 0}
  validate :assert_type_is_allowed_for_groups
  validate :assert_template_on_layer_group
  validate :assert_application_closing_is_after_opening
  validate :assert_required_contact_attrs_valid
  validate :assert_hidden_contact_attrs_valid
  validate :validate_visible_contact_attributes
  validates_associated :application_questions, :admin_questions

  ### CALLBACKS

  before_validation :set_self_in_nested
  before_validation :set_signature, if: :signature_confirmation?
  before_validation :prefill_shared_access_token, unless: :shared_access_token?
  before_validation :disable_contact_notification, unless: :contact_id?

  accepts_nested_attributes_for :dates, :application_questions, :admin_questions,
    allow_destroy: true

  ### SCOPES

  scope :future, -> {
    joins(:dates).where(
      "event_dates.start_at > :now OR event_dates.finish_at > :now", now: Time.zone.now
    ).distinct
  }

  scope :application_period_open, -> {
    today = Time.zone.today
    where("events.application_opening_at IS NULL OR events.application_opening_at <= ?", today)
      .where("events.application_closing_at IS NULL OR events.application_closing_at >= ?", today)
  }

  scope :without_templates, -> { where(template: false) }
  scope :with_templates, -> { unscope(where: :template) }
  scope :templates, -> { with_templates.where(template: true) }

  scope :templates_in_hierarchy, ->(groups) {
    layer_ids = groups.map(&:layer_group_id).uniq
    hierarchy_ids = groups.flat_map { |g| g.hierarchy.pluck(:layer_group_id) }.uniq

    templates.joins(:groups)
      .where(
        "groups.layer_group_id IN (?) OR (groups.layer_group_id IN (?) AND events.inherit IS TRUE)",
        layer_ids, hierarchy_ids
      )
      .distinct
  }

  default_scope { without_templates if column_names.include?("template") }

  ### CLASS METHODS

  class << self
    # Default scope for event lists
    def list
      subquery = joins(:dates, :translations)
        .select("events.*", "event_dates.start_at", *list_translation_columns)

      Event
        .unscoped
        .select("events.*")
        .from(subquery.unscope(:order).distinct_on(:id), :events)
        .order("start_at")
        .preload(:dates)
    end

    def list_translation_columns
      (Event::Translation.column_names - ["id", "event_id", "created_at", "updated_at"])
        .map { |col| "event_translations.#{col}" }
    end

    def preload_all_dates
      all.extending(Event::PreloadAllDates)
    end

    def applicable_templates(group, event_type: nil)
      event_type = nil if event_type == Event.sti_name
      templates_in_hierarchy([group]).where(type: event_type)
        .left_join_translation
        .includes(:translations)
        .select("events.*", "event_translations.name")
        .order("event_translations.name NULLS LAST")
    end

    # Events with at least one date in the given year
    def in_year(year, subquery = false)
      year = Time.zone.today.year if year.to_i <= 0
      start_at = Time.zone.parse "#{year}-01-01"
      finish_at = start_at + 1.year
      if subquery
        where(start_at: [start_at...finish_at])
      else
        joins(:dates).where(event_dates: {start_at: [start_at...finish_at]})
      end
    end

    # Event with start and end-date overlay
    def between(start_date, end_date)
      return none if start_date.nil? || end_date.nil?

      joins(:dates)
        .where("event_dates.start_at <= :end_date AND event_dates.finish_at >= :start_date " \
              "OR event_dates.start_at <= :end_date AND event_dates.start_at >= :start_date",
          start_date: start_date.beginning_of_day, end_date: end_date.end_of_day)
        .distinct
    end

    def before_or_on(date)
      joins(:dates).where(event_dates: {start_at: ..date.end_of_day}).distinct
    end

    def after_or_on(date = Time.zone.today)
      joins(:dates)
        .where("(event_dates.finish_at IS NULL AND event_dates.start_at >= :date) OR " \
              "(event_dates.finish_at IS NOT NULL AND event_dates.finish_at >= :date)",
          date: date.beginning_of_day)
        .distinct
    end
    alias_method :upcoming, :after_or_on

    # Events ran in the past, i.e. events finished before the given date.
    def in_the_past(date = Time.zone.today)
      where.not(id: after_or_on(date).select(:event_id))
    end

    # Events from groups in the hierarchy of the given user.
    def in_hierarchy(user)
      with_group_id(user.groups_hierarchy_ids)
    end

    # Events belonging to the given group ids
    def with_group_id(group_ids)
      joins(:groups).where(groups: {id: group_ids})
    end

    # Events that are open for applications.
    def application_possible
      application_period_open
        .where("events.maximum_participants IS NULL OR events.maximum_participants <= 0 OR " \
            "events.participant_count < events.maximum_participants")
    end

    def places_available
      where("(COALESCE(events.maximum_participants, 0) = 0) OR " \
            "(participant_count < events.maximum_participants)")
    end

    def label
      model_name.human
    end

    def label_plural
      model_name.human(count: 2)
    end

    def type_name
      (self == base_class) ? "simple" : name.demodulize.underscore
    end

    def all_types
      [Event] + Event.subclasses
    end

    # Return the event type with the given sti_name or raise an exception if not found
    def find_event_type!(sti_name)
      type = all_types.detect { |t| t.sti_name == sti_name }
      raise ActiveRecord::RecordNotFound, "No event type '#{sti_name}' found" if type.nil?

      type
    end

    def leader_types
      role_types.select(&:leader?)
    end

    def participant_types
      role_types.select(&:participant?)
    end

    # Return the role type with the given sti_name or raise an exception if not found
    def find_role_type!(sti_name)
      type = role_types.detect { |t| t.sti_name == sti_name }
      raise ActiveRecord::RecordNotFound, "No role '#{sti_name}' found" if type.nil?

      type
    end

    # Used by wagons to register additional event roles
    def register_role_type(type)
      ensure_role_type!(type)
      role_types << type
    end

    # Used by wagons to register additional event roles
    def disable_role_type(type)
      ensure_role_type!(type)
      self.role_types -= [type]
    end

    def ensure_role_type!(type)
      return if type < Event::Role
      raise ArgumentError, "#{type} must be a subclass of Event::Role"
    end

    def tags
      Event.tags_on(:tags).order(:name).pluck(:name)
    end

    def filter_attrs
      filterable_attrs.map do |key, type|
        type = :string if translated_attribute_names.include?(key.to_sym)
        type ||= columns_hash.fetch(key.to_s).type
        [key.to_sym, {label: human_attribute_name(key), type: type}]
      end.to_h
    end
  end

  ### INSTANCE METHODS

  delegate :participant_types, :find_role_type!, to: :singleton_class

  def to_s(_format = :default)
    name || I18n.t("activerecord.attributes.event.no_name")
  end

  def label_detail
    "#{number} #{group_names}"
  end

  def group_names
    groups.join(", ")
  end

  def supports_application_details?
    participant_types.present?
  end

  def application_duration
    Duration.new(application_opening_at, application_closing_at)
  end

  # May participants apply now?
  def application_possible?
    application_period_open? && places_or_waiting_list_available?
  end

  def places_or_waiting_list_available?
    places_available? || waiting_list_available?
  end

  def init_questions
    application_questions << derive_default_questions(admin: false)
    admin_questions << derive_default_questions(admin: true)
  end

  def course?
    is_a?(Event::Course)
  end

  def course_kind?
    kind_class == Event::Kind && kind.present?
  end

  def duplicate # rubocop:disable Metrics/AbcSize,Metrics/MethodLength splitting this up does not make it better
    Event.build(attributes_for_duplicate).tap do |event|
      event.groups = groups unless template?
      event.state = nil
      event.application_opening_at = nil
      event.application_closing_at = nil
      event.participant_count = 0
      event.applicant_count = 0
      event.teamer_count = 0
      event.template = false
      event.inherit = false
      # rubocop:disable Rails/FindEach -- questions per event are few, order must be preserved
      application_questions.includes(:question_visibilities).each do |q|
        new_question = event.application_questions.build(q.attributes.excluding("id"))
        new_question.visible_role_types = q.visible_role_types
      end
      admin_questions.includes(:question_visibilities).each do |q|
        new_question = event.admin_questions.build(q.attributes.excluding("id"))
        new_question.visible_role_types = q.visible_role_types
      end
      # rubocop:enable Rails/FindEach
    end
  end

  def places_available?
    maximum_participants.to_i.zero? || participant_count < maximum_participants
  end

  def waiting_list_available?
    self.class.supports_applications && attr_used?(:waiting_list) && waiting_list?
  end

  def globally_visible
    visible = self[:globally_visible]

    return Settings.event.globally_visible_by_default if visible.nil?

    visible
  end

  def globally_visible?
    !!globally_visible
  end

  def token_accessible?(token)
    return false if shared_access_token.nil? || token.nil?

    Devise.secure_compare(token, shared_access_token)
  end

  def maximum_participants_reached?
    return false if maximum_participants.blank?

    participant_count >= maximum_participants
  end

  def application_period_open?
    (!application_opening_at? || application_opening_at <= Time.zone.today) &&
      (!application_closing_at? || application_closing_at >= Time.zone.today)
  end

  def start_at
    dates.map(&:start_at).min
  end

  # Event dates can have no finish_at date, if so, we want to return the latest start_at date
  def finish_at
    dates.flat_map { [_1.start_at, _1.finish_at] }.compact.max
  end

  def contact_attribute_visible?(attr)
    visible_contact_attributes.map(&:to_s).include?(attr.to_s)
  end

  def plain_text_description
    return if description.blank?

    description.to_plain_text
  end

  private

  def derive_default_questions(admin:)
    Event::QuestionTemplate
      .applicable_to(groups, event_type: self.class.sti_name, default: true, admin:)
      .map.with_index(1) do |template, position|
        template.derive_question.tap { |question| question.position = position }
      end
  end

  def assert_type_is_allowed_for_groups # rubocop:disable Metrics/CyclomaticComplexity
    master = groups.try(:first)
    return unless master

    if groups.any? { |g| g.class != master.class }
      errors.add(:group_ids, :must_have_same_type)
    elsif type && !master.class.event_types.collect(&:sti_name).include?(type)
      errors.add(:type, :type_not_allowed)
    end
  end

  def assert_template_on_layer_group
    return unless template?

    errors.add(:groups, :must_be_layer) if groups.any? { |g| !g.layer? }
  end

  def assert_application_closing_is_after_opening
    unless application_duration.meaningful?
      errors.add(:application_closing_at, :must_be_after_opening)
    end
  end

  def set_self_in_nested
    # don't try to set self in frozen nested attributes (-> marked for destroy)
    (dates + application_questions + admin_questions).each do |e|
      e.event = self unless e.frozen?
    end
  end

  def valid_contact_attr?(attr)
    (
      Event.possible_contact_attrs +
      Event.possible_contact_associations
    ).map(&:to_s).include?(attr.to_s)
  end

  def assert_required_contact_attrs_valid # rubocop:disable Metrics/CyclomaticComplexity
    required_contact_attrs.map(&:to_s).each do |a|
      unless valid_contact_attr?(a) &&
          Event.possible_contact_associations
              .map(&:to_s).exclude?(a)
        errors.add(:base, :contact_attr_invalid, attribute: a)
      end

      if hidden_contact_attrs.include?(a)
        errors.add(:base, :contact_attr_hidden_required, attribute: a)
      end
    end
  end

  def assert_hidden_contact_attrs_valid
    hidden_contact_attrs.map(&:to_sym).each do |a|
      unless valid_contact_attr?(a)
        errors.add(:base, :contact_attr_invalid, attribute: a)
      end
      if Event.mandatory_contact_attrs.include?(a)
        errors.add(:base, :contact_attr_mandatory, attribute: a)
      end
    end
  end

  def validate_visible_contact_attributes
    return if visible_contact_attributes.blank? || contact_id.blank?

    unless visible_contact_attributes.all? { |attr|
      ALLOWED_VISIBLE_CONTACT_ATTRIBUTES.include?(attr)
    }
      errors.add(:visible_contact_attributes, :inclusion)
    end
  end

  def set_signature
    self.signature = true
  end

  def disable_contact_notification
    self.notify_contact_on_participations = false
  end

  def prefill_shared_access_token
    self.shared_access_token ||= Devise.friendly_token
  end

  def attributes_for_duplicate
    attributes.excluding("id")
  end
end
