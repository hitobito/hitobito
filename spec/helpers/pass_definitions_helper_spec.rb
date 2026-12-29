#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe PassDefinitionsHelper do
  describe "#pass_definition_template_label" do
    it "translates registered template keys" do
      expect(helper.pass_definition_template_label("default")).to eq "Standard"
    end

    it "falls back to the titleized key" do
      expect(helper.pass_definition_template_label("member_card")).to eq "Member Card"
    end
  end

  it "#format_pass_definition_background_color renders a colored dot with the hex value" do
    definition = PassDefinition.new(background_color: "#0066cc")
    html = helper.format_pass_definition_background_color(definition)
    expect(html).to have_css("span[style*='background:#0066cc']")
    expect(html).to include("#0066cc")
  end
end
