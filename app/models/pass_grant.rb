# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito

# == Schema Information
#
# Table name: pass_grants
#
#  id                 :bigint           not null, primary key
#  grantor_type       :string           not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  grantor_id         :bigint           not null
#  pass_definition_id :bigint           not null
#
# Indexes
#
#  idx_pass_grants_unique  (pass_definition_id,grantor_type,grantor_id) UNIQUE
#
class PassGrant < ActiveRecord::Base
  include RelatedRoleType::Assigners

  ### ASSOCIATIONS

  belongs_to :pass_definition
  belongs_to :grantor, polymorphic: true # Group (Event in future phase)
  has_many :related_role_types, as: :relation, dependent: :destroy, autosave: true

  # Future: include RelatedQualificationType::Assigners (qualification-based passes).
  # Future: has_many :related_qualification_types, as: :relation, dependent: :destroy

  ### VALIDATIONS

  validates_by_schema

  # Extracted as method for Future Phase extensibility (qualification-based passes).
  # Will become: has_role_types_or_qualification_types
  validate :has_eligibility_criteria
  validates :grantor_id, uniqueness: {scope: [:pass_definition_id, :grantor_type]}
  validates :grantor_id, inclusion: {in: ->(grant) { grant.possible_groups.pluck(:id) },
                                     message: :group_not_allowed,
                                     if: -> { grantor.is_a?(Group) }}
  validates :grantor_type, presence: true
  validate :assert_role_types_of_grantor

  ### CALLBACKS

  after_destroy :populate_passes, unless: :destroyed_by_association
  after_save :populate_passes

  ### SCOPES

  scope :group_grants, -> { where(grantor_type: "Group") }

  ### INSTANCE METHODS

  def grouped_role_types
    group_assigned_role_types(grantor.class)
  end

  def possible_groups
    pass_definition.owner.self_and_descendants.without_deleted.without_archived
  end

  def role_types=(types)
    @role_types = Array(types.presence)
    related_role_types.each do |related|
      related.mark_for_destruction if @role_types.exclude?(related.role_type)
    end
    (@role_types - related_role_types.map(&:role_type)).each do |type|
      related_role_types.build(role_type: type)
    end
  end

  private

  def populate_passes
    PassPopulateJob.new(pass_definition_id).enqueue!
  end

  def assert_role_types_of_grantor
    return unless grantor

    grantor_role_types = Role::TypeList.new(grantor.class).flatten.map(&:sti_name)
    errors.add(:related_role_types, :invalid) if (role_types - grantor_role_types).any?
  end

  def has_eligibility_criteria
    if related_role_types.reject(&:marked_for_destruction?).empty?
      errors.add(:related_role_types, :blank)
    end
  end
end
