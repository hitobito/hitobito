#  frozen_string_literal: true

#  Copyright (c) 2026, Hitobito AG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

class AddMissingIndices < ActiveRecord::Migration[8.1]
  def change
    add_index :service_tokens, :token, unique: true
    add_index :people, :membership_verify_token, unique: true,
      where: "membership_verify_token IS NOT NULL"
    add_index :mounted_attributes, [:entry_type, :entry_id, :key], unique: true
    add_index :event_kind_qualification_kinds, :event_kind_id
    add_index :event_kind_qualification_kinds, :qualification_kind_id
  end
end
