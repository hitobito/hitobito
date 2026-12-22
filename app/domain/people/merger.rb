# frozen_string_literal: true

#  Copyright (c) 2012-2022, Die Mitte. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

module People
  ValidationError = Data.define(:model) do
    def to_s = "#{label}: #{errors}"

    private

    def label = "#{model.class.model_name.human}(#{model.persisted? ? model.id : model})"

    def errors = model.errors.full_messages.join(", ")
  end

  class Merger
    attr_reader :validation_errors

    def initialize(source, target, actor)
      @source = source
      @target = target
      @actor = actor
      @validation_errors = []
    end

    def merge!
      Person.transaction do
        create_log_entry
        merge_associations
        # remove src person first to avoid validation errors (e.g. uniqueness)
        @source.reload.destroy!
        merge_person_attrs
      end
    end

    private

    def merge_associations # rubocop:todo Metrics/MethodLength
      merge_roles
      merge_contactables(:additional_emails, :email)
      merge_contactables(:phone_numbers, :number)
      merge_contactables(:social_accounts, :name, match_label: true)
      merge_association(:received_invoices, :recipient, validate: false)
      merge_association(:notes, :subject)
      merge_association(:authored_notes, :author)
      merge_association(:event_responsibilities, :contact)
      merge_association(:group_responsibilities, :contact)
      merge_association(:family_members, :person, unique_attr: :other_id)
      merge_association(:subscriptions, :subscriber, unique_attr: :mailing_list_id)
      merge_association(:event_invitations, :person, unique_attr: :event_id)
      merge_association(:event_participations, :person, unique_attr: :event_id)
      merge_association(:add_requests, :person, unique_attr: :body_id)
      merge_association(:taggings, :taggable, unique_attr: :tag_id)
      merge_qualifications
      merge_household
      merge_people_managers
      merge_people_manageds
    end

    def merge_contactables(assoc, key, match_label: false)
      @source.send(assoc).each do |c|
        find_attrs = {key => c.send(key)}
        find_attrs[:label] = c.label if match_label
        existing = @target.send(assoc).find_by(find_attrs)
        # do not merge invalid contactables
        next if existing.present? || !c.valid?

        copy_contactable_to_target(c)
      end
    end

    def copy_contactable_to_target(contact_account)
      copy = copy_for_target(contact_account)
      return copy.save! if copy.valid?

      if copy.errors.of_kind?(:category, :already_assigned)
        fallback = copy_in_other_category(copy)
        return fallback.save! if fallback.valid?

        copy.errors.merge!(fallback.errors)
      end
      validation_errors << ValidationError.new(copy)
    end

    def copy_for_target(contact_account)
      contact_account.dup.tap { |copy| copy.contactable = @target }
    end

    def copy_in_other_category(copy)
      copy_for_target(copy).tap do |fallback|
        fallback.label = copy.category_label
        fallback.category = ContactAccountCategory.other.find_by!(
          contact_account_type: copy.category.contact_account_type,
          contactable_type: copy.category.contactable_type
        )
      end
    end

    def merge_roles
      @source.roles.with_inactive.each do |src_role|
        dst_role = Role.find_or_initialize_by(
          role_attrs(src_role).merge(person: @target)
        )

        next unless dst_role.new_record?

        dst_role.save!
      end
    end

    def merge_association(assoc, key, unique_attr: nil, validate: true)
      @source.send(assoc).each do |a|
        next if unique_attr && @target.send(assoc).pluck(unique_attr).include?(a.send(unique_attr))

        update_assoicated_model(a, key, validate)
      end
    end

    def update_assoicated_model(a, key, validate)
      if validate
        a.update!(key => @target)
      else
        a.update_attribute!(key, @target)
      end
    rescue ActiveRecord::RecordInvalid
      validation_errors << ValidationError.new(a)
      a.update_attribute!(key, @target)
    end

    def merge_qualifications
      @source.qualifications.each do |qualification|
        next if @target.qualifications
          # rubocop:todo Layout/LineLength
          .where("start_at = :start_at OR finish_at = :finish_at", start_at: qualification.start_at, finish_at: qualification.finish_at)
          # rubocop:enable Layout/LineLength
          .pluck(:qualification_kind_id).include?(qualification.qualification_kind_id)

        qualification.update!(person: @target)
      end
    end

    def merge_household
      return if @source.household.blank?

      if @target.household.present?
        @source.household.remove(@source).save!
      else
        @source.household.add(@target).save!
      end
    end

    def merge_people_managers
      return unless @target.people_managers.any?

      @source.people_managers.each do |pm|
        next if PeopleManager.exists?(managed: @target, manager: pm.manager)

        dup = pm.dup
        dup.managed = @target
        dup.save!
      end
    end

    def merge_people_manageds
      return unless @target.people_manageds.any?

      @source.people_manageds.each do |pm|
        next if PeopleManager.exists?(manager: @target, managed: pm.managed)

        dup = pm.dup
        dup.manager = @target
        dup.save!
      end
    end

    def merge_person_attrs
      copied_attrs = copy_attrs_blank_in_target
      attach_picture
      revert_invalid_attrs(copied_attrs) unless @target.valid?
      @target.save!
    end

    def copy_attrs_blank_in_target
      Person::MERGABLE_ATTRS.select { |attr| @target.send(attr).blank? }.each do |attr|
        @target.send(:"#{attr}=", @source.send(attr))
      end
    end

    def attach_picture
      return if @target.picture.attached?
      return unless @source.picture.attached?

      @target.picture.attach(@source.picture.blob)
    end

    def revert_invalid_attrs(copied_attrs)
      validation_errors << ValidationError.new(target_with_errors_before_revert)
      @target.restore_attributes(copied_attrs & @target.errors.attribute_names)
    end

    # saving the target clears its errors
    def target_with_errors_before_revert
      @target.dup.tap { |copy| copy.errors.merge!(@target.errors) }
    end

    def create_log_entry
      PaperTrail::Version.create!(main: @target,
        item: @target,
        whodunnit: @actor.id,
        event: :person_merge,
        object_changes: source_details)
    end

    def source_details
      source_attrs.merge(source_roles).to_yaml
    end

    def source_attrs
      Person::MERGABLE_ATTRS.each_with_object({}) do |a, h|
        value = @source.send(a)
        next if value.blank?

        h[a] = value
      end
    end

    def source_roles
      roles = @source.roles
      return {} if roles.empty?

      roles = roles.collect do |r|
        "#{r} (#{r.group.with_layer.join(" / ")})"
      end

      {roles: roles}
    end

    def role_attrs(src_role)
      role_attr_keys(src_role).index_with do |key|
        src_role.send(key)
      end
    end

    def role_attr_keys(src_role)
      attributes = src_role.used_attributes +
        [:type, :group, :start_on, :end_on] -
        src_role.merge_excluded_attributes
      attributes.uniq
    end
  end
end
