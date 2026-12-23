#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

module Import
  class Person
    delegate :save, :new_record?, :persisted?, to: :person

    attr_reader :person, :attributes, :override, :can_manage_tags, :can_create_tags, :role,
      :phone_numbers, :social_accounts, :additional_emails, :tags, :ignored_tags,
      :imported_attributes, :imported_accounts

    ROLE_ATTRIBUTES = %w[start_on end_on]

    class << self
      def fields
        all = person_attributes +
          Import::ContactAccountFields.new(AdditionalEmail).fields +
          Import::ContactAccountFields.new(PhoneNumber).fields +
          Import::ContactAccountFields.new(SocialAccount).fields +
          tag_attributes +
          role_attributes

        all.sort_by { |entry| entry[:value] }
      end

      def person_attributes
        relevant_attributes.map! do |name|
          {key: name, value: ::Person.human_attribute_name(name, default: "")}
        end
      end

      def tag_attributes
        [{key: "tags", value: ActsAsTaggableOn::Tag.model_name.human(count: 2)}]
      end

      def role_attributes
        ROLE_ATTRIBUTES.map do |attr|
          {key: attr, value: Role.human_attribute_name(attr)}
        end
      end

      # alle attributes - technische attributes
      def relevant_attributes
        ::Person.column_names -
          ::Person::INTERNAL_ATTRS.map(&:to_s) -
          %w[picture primary_group_id tags] +
          %w[id]
      end
    end

    def initialize(person, attributes, options = {})
      @person = person
      @override = options[:override]
      @can_manage_tags = options[:can_manage_tags]
      @can_create_tags = options.fetch(:can_create_tags, true)
      prepare(attributes)
    end

    def populate
      assign_attributes
      assign_accounts(additional_emails, person.additional_emails)
      assign_accounts(phone_numbers, person.phone_numbers)
      assign_accounts(social_accounts, person.social_accounts)
      assign_tags
    end

    def add_role(group, role_type, role_attributes = {})
      return if person.roles.any? { |role| role.group == group && role.type == role_type.sti_name }

      @role = person.roles.build(role_attributes)
      @role.group = group
      @role.type = role_type.sti_name
      @role
    end

    def human_errors
      person.errors.messages.map do |key, value|
        (key == :base) ? value : "#{::Person.human_attribute_name(key)} #{value.join(", ")}"
      end.flatten.join(", ")
    end

    def valid?
      person.errors.empty? && person.valid?
    end

    # assert that csv does not contain emails multiple times.
    def email_unique?(imported_emails)
      if person.email?
        case imported_emails[person.email]
        when person.object_id
          true
        when nil
          imported_emails[person.email] = person.object_id
          true
        else
          person.errors.add(:email, :taken)
          false
        end
      else
        true
      end
    end

    private

    def prepare(attributes)
      @attributes = attributes
      @imported_accounts = []
      @ignored_tags = []
      @additional_emails = extract_contact_fields(AdditionalEmail)
      @phone_numbers = extract_contact_fields(PhoneNumber)
      @social_accounts = extract_contact_fields(SocialAccount)
      @tags = extract_tags
    end

    def assign_attributes
      @imported_attributes =
        if override || person.new_record?
          attributes
        else
          attributes.select { |key, _v| key == "id" || person.attributes[key].blank? }
        end
      person.attributes = imported_attributes
    end

    def assign_accounts(accounts, association)
      accounts.each do |imported|
        existing = association.detect { |a| a.category_id == imported[:category_id] }
        if existing.nil?
          imported_accounts << association.build(imported)
        elsif override
          existing.attributes = imported
          imported_accounts << existing
        end
      end
    end

    def assign_tags
      return unless can_manage_tags

      if override
        person.tag_list = tags.to_s
      else
        person.tag_list.add(tags)
      end
    end

    def extract_contact_fields(model)
      fields = ContactAccountFields.new(model)
      keys = fields.keys.select { |key| attributes.key?(key) }
      keys.map do |key|
        category = fields.category_for(key)
        value = attributes.delete(key)
        {model.value_attr => value, :category_id => category&.id} if value.present?
      end.compact
    end

    def extract_tags
      tags = attributes.delete("tags")
      return unless can_manage_tags

      tag_list = ActsAsTaggableOn.default_parser.new(tags.to_s.split(",").map(&:strip)).parse
      @ignored_tags = ActsAsTaggableOn::Tag.unknown_names(tag_list) unless can_create_tags
      tag_list.remove(*ignored_tags)
    end
  end
end
