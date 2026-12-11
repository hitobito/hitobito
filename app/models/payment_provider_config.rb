# frozen_string_literal: true

#  Copyright (c) 2021-2026, Die Mitte Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# == Schema Information
#
# Table name: payment_provider_configs
#
#  id                 :bigint           not null, primary key
#  encrypted_keys     :text
#  encrypted_password :string
#  legacy_25_ebics    :boolean          default(TRUE), not null
#  partner_identifier :string
#  payment_provider   :string
#  status             :integer          default("draft"), not null
#  synced_at          :datetime
#  user_identifier    :string
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  invoice_config_id  :bigint
#
# Indexes
#
#  index_payment_provider_configs_on_config_provider_and_legacy  (invoice_config_id,payment_provider,legacy_25_ebics) UNIQUE
#  index_payment_provider_configs_on_invoice_config_id           (invoice_config_id)
#
class PaymentProviderConfig < ActiveRecord::Base
  include Encryptable
  include I18nEnums

  enum :status, [:draft, :pending, :registered]
  i18n_enum :payment_provider, Settings.payment_providers.map(&:name)

  belongs_to :invoice_config

  serialize :encrypted_keys, coder: YAML
  serialize :encrypted_password, coder: YAML

  scope :initialized, -> { where(status: [:pending, :registered]) }
  scope :list, -> { order(:payment_provider, :legacy_25_ebics) }

  attr_encrypted :keys, :password

  def to_s
    "#{self.class.model_name.human} #{id}: " + [
      invoice_config&.group,
      payment_provider_name
    ].compact.join(" <-> ")
  end

  def payment_provider_name
    I18n.t(
      payment_provider,
      scope: "activerecord.attributes.payment_provider_config.payment_providers"
    )
  end

  def empty?
    partner_identifier.blank? && user_identifier.blank?
  end

  def with_payment_provider(provider)
    self.payment_provider = provider
  end

  def ebics_version
    legacy_25_ebics? ? Epics::Keyring::VERSION_25 : Epics::Keyring::VERSION_30
  end

  def ebics_version_label
    legacy_25_ebics? ? "EBICS 2.5" : "EBICS 3.0"
  end

  def ebics_required_fields_present?
    payment_provider.present? &&
      user_identifier.present? &&
      partner_identifier.present? &&
      password.present?
  end

  def self.used_legacy_25_ebics_flags
    flags = []
    flags << false if FeatureGate.enabled?("invoices.ebics.ebics_30")
    flags << true if FeatureGate.enabled?("invoices.ebics.legacy_ebics_25") || flags.empty?
    flags
  end
end
