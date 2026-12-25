# frozen_string_literal: true

#  Copyright (c) 2012-2021, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class RoleAbility < AbilityDsl::Base
  include AbilityDsl::Constraints::Group

  on(Role) do
    class_side(:role_types, :details, :index).all

    permission(:group_full).may(:show, :create, :update, :destroy, :terminate)
      .in_same_group_if_active

    permission(:group_and_below_full).may(:show, :create, :update, :destroy, :terminate)
      .in_same_group_or_below_if_active

    permission(:layer_full).may(:show, :create, :create_in_subgroup, :update, :destroy, :terminate)
      .in_same_layer_if_active

    permission(:layer_and_below_full)
      .may(:show, :create, :create_in_subgroup, :update, :destroy, :terminate)
      .in_same_layer_or_visible_below

    permission(:any).may(:terminate).her_own

    permission(:admin).may(:destroy).ended_if_editable_in_history

    general.non_restricted
    general(:create).group_not_deleted_or_archived
    general(:update).in_active_group
    general(:destroy).not_permission_giving_in_active_group
  end

  def in_same_layer_or_visible_below
    return false unless in_active_group

    in_same_layer ||
      (in_same_layer_or_below &&
        (subject.visible_from_above? || can_see_invisible_in_layer_or_above))
  end

  def non_restricted
    !subject.restricted?
  end

  # A role giving the current user the permission required to edit/destroy this very role.
  # Should not be removed because this cannot be undone by the user.
  def not_permission_giving
    not_own_role? ||
      ([:layer_and_below_full, :layer_full, :group_full] & subject.permissions).blank?
  end

  def not_permission_giving_in_active_group
    not_permission_giving && in_active_group
  end

  def not_own_role?
    subject.person_id != user.id
  end

  def can_see_invisible_in_layer_or_above
    contains_any?(group.layer_hierarchy.collect(&:id), user_see_invisible_layer_ids)
  end

  def her_own
    subject.person_id == user.id
  end

  def ended_if_editable_in_history
    subject.ended? && FeatureGate.enabled?("people.edit_roles_in_history")
  end

  private

  def group
    subject.group
  end
end
