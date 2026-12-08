#  Copyright (c) 2018 - 2026, Pfadibewegung Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# == Schema Information
#
# Table name: service_tokens
#
#  id                            :integer          not null, primary key
#  description                   :text
#  event_participations          :boolean          default(FALSE), not null
#  events                        :boolean          default(FALSE)
#  groups                        :boolean          default(FALSE)
#  invoices                      :boolean          default(FALSE), not null
#  last_access                   :datetime
#  mailing_lists                 :boolean          default(FALSE), not null
#  name                          :string           not null
#  people                        :boolean          default(FALSE)
#  permission                    :string           default("layer_read"), not null
#  qualifications                :boolean          default(FALSE), not null
#  register_event_participations :boolean          default(FALSE), not null
#  register_people               :boolean          default(FALSE), not null
#  token                         :string           not null
#  created_at                    :datetime         not null
#  updated_at                    :datetime         not null
#  layer_group_id                :integer          not null
#
class ServiceToken < ActiveRecord::Base
  include I18nEnums

  PERMISSIONS = %w[layer_read
    layer_and_below_read
    layer_full
    layer_and_below_full]

  NON_SCOPE_ATTRIBUTES = %w[
    id name description permission last_access token
    layer_group_id created_at updated_at
  ]

  # Scopes that no permission of a person grants, so OAuth access tokens could never use them.
  SERVICE_TOKEN_ONLY_SCOPES = %w[register_event_participations]

  i18n_enum :permission, PERMISSIONS, queries: true

  belongs_to :layer, class_name: "Group", foreign_key: :layer_group_id
  has_many :cors_origins, as: :auth_method, dependent: :delete_all

  accepts_nested_attributes_for :cors_origins, allow_destroy: true

  before_validation :generate_token!, on: :create

  devise :timeoutable

  validates :token, uniqueness: {case_sensitive: false}, presence: true
  validates :name, uniqueness: {scope: :layer_group_id, case_sensitive: false}, presence: true
  validates_by_schema

  def to_s
    name
  end

  def permitted_groups
    if permission.to_s.include?("_and_below_")
      layer.self_and_descendants
    else
      layer.groups_in_same_layer
    end
  end

  def dynamic_user
    Person.new do |p|
      role = Role.new
      role.group = layer
      role.permissions = [permission.to_sym]
      role.permissions << :finance if invoices?
      p.groups = [layer]
      p.roles = [role]
      p.service_token = self
    end
  end

  def dynamic_user_ability
    @dynamic_user_ability ||= Ability.new(dynamic_user)
  end

  def self.possible_scopes
    return [] unless ActiveRecord::Base.connection.data_source_exists?(table_name)

    ServiceToken.column_names - NON_SCOPE_ATTRIBUTES - disabled_scopes
  rescue ActiveRecord::NoDatabaseError
    []
  end

  def self.disabled_scopes
    FeatureGate.enabled?("event.api_registrations") ? [] : %w[register_event_participations]
  end

  def scopes
    self.class.possible_scopes.select { |scope| send(scope) }
  end

  private

  def generate_token!
    loop do
      token = Devise.friendly_token(50)
      unless ServiceToken.exists?(token: token)
        self.token = token
        break
      end
    end
  end
end
