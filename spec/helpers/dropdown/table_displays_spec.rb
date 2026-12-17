# frozen_string_literal: true

#  Copyright (c) 2026, Hitobito AG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe Dropdown::TableDisplays do
  include Rails.application.routes.url_helpers
  include FormatHelper
  include LayoutHelper
  include UtilityHelper

  let(:participation) { event_participations(:top) }
  let(:current_person) { people(:top_leader) }
  let(:parent) { participation.event }

  subject(:dom) { Capybara::Node::Simple.new(described_class.new(self, [participation]).to_s) }

  let(:labels) { dom.all("ul.dropdown-menu li label").map(&:text) }

  it "lists question columns by position after the alphabetical single columns" do
    expect(labels).to eq [
      "Bemerkungen",
      "Firma",
      "Firmenname",
      "Geburtstag",
      "Geschlecht",
      "Haupt-E-Mail",
      "Hauptebene",
      "Kanton",
      "Land",
      "Sprache",
      "GA oder Halbtax?",
      "Sonst noch was?",
      "Ich bin Vegetarier"
    ]
  end
end
