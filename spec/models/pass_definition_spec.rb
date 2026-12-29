# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito

require "spec_helper"

describe PassDefinition do
  subject(:definition) { Fabricate.build(:pass_definition, owner: groups(:top_layer)) }

  it "is valid with default attributes" do
    expect(definition).to be_valid
  end

  context "validations" do
    it "requires a name" do
      definition.name = nil
      expect(definition).not_to be_valid
      expect(definition.errors[:name]).to include(match(/muss ausgefüllt|blank/i))
    end

    it "requires a template_key" do
      definition.template_key = nil
      expect(definition).not_to be_valid
      expect(definition.errors[:template_key]).to be_present
    end

    it "validates template_key is registered" do
      definition.template_key = "nonexistent"
      expect(definition).not_to be_valid
      expect(definition.errors[:template_key]).to be_present
    end

    it "requires a background_color" do
      definition.background_color = nil
      expect(definition).not_to be_valid
      expect(definition.errors[:background_color]).to be_present
    end

    it "validates background_color hex format" do
      definition.background_color = "red"
      expect(definition).not_to be_valid
      expect(definition.errors[:background_color]).to be_present
    end

    it "accepts valid hex colors" do
      definition.background_color = "#ff00aa"
      expect(definition).to be_valid
    end

    it "accepts uppercase hex colors" do
      definition.background_color = "#FF00AA"
      expect(definition).to be_valid
    end

    it "rejects short hex colors" do
      definition.background_color = "#f0a"
      expect(definition).not_to be_valid
    end
  end

  it "#template returns the registered template" do
    template = definition.template
    expect(template).to be_a(Passes::TemplateRegistry::Template)
    expect(template.pass_view_partial).to eq("default")
    expect(template.wallet_data_provider).to eq(Passes::WalletDataProvider)
    expect(template.pdf_class).to be_present
  end

  it "#to_s returns the name" do
    expect(definition.to_s).to eq definition.name
  end

  it ".human_attribute_name suffixes localized logos with their language" do
    expect(described_class.human_attribute_name(:logo_banner_fr)).to eq "Logo Querformat (FR)"
    expect(described_class.human_attribute_name(:logo_banner)).to eq "Logo Querformat"
  end

  it ".human_attribute_name omits the language suffix with a single language" do
    allow(Globalized).to receive(:globalize_inputs?).and_return(false)
    expect(described_class.human_attribute_name(:logo_banner_de)).to eq "Logo Querformat"
  end

  context "#remove_<logo>=" do
    before do
      definition.logo_secondary_de.attach(io: file_fixture("logo-secondary.png").open,
        filename: "secondary.png", content_type: "image/png")
      definition.save!
    end

    it "removes the logo on save" do
      definition.update!(remove_logo_secondary_de: "1")
      expect(definition.reload.logo_secondary_de).not_to be_attached
    end

    it "keeps the logo when unchecked" do
      definition.update!(remove_logo_secondary_de: "0")
      expect(definition.reload.logo_secondary_de).to be_attached
    end

    it "keeps a logo uploaded at the same time" do
      definition.update!(
        logo_secondary_de: Rack::Test::UploadedFile.new(file_fixture("logo-banner.png"), "image/png"),
        remove_logo_secondary_de: "1"
      )
      expect(definition.reload.logo_secondary_de.filename.to_s).to eq "logo-banner.png"
    end

    it "keeps the logo when the definition is invalid without it" do
      expect(definition.update(remove_logo_icon_de: "1")).to be false
      expect(definition.errors[:logo_icon]).to be_present
      expect(definition.reload.logo_icon_de).to be_attached
    end

    it "keeps the removal flag when the definition is invalid" do
      expect(definition.update(name: "", remove_logo_secondary_de: "1")).to be false
      expect(definition.remove_logo_secondary_de).to be true
    end
  end

  context "#destroy" do
    before { definition.save! }

    let(:pass) { Fabricate(:pass, pass_definition: definition, person: people(:top_leader)) }

    it "destroys the definition with passes not installed in a wallet" do
      Fabricate(:wallets_pass_installation, pass: pass, state: :revoked)
      expect { definition.destroy }.to change { Pass.count }.by(-1)
      expect(definition).to be_destroyed
    end

    it "is prevented while passes are installed in a wallet" do
      Fabricate(:wallets_pass_installation, pass: pass, state: :expired)
      expect(definition.destroy).to be false
      expect(definition.errors[:base]).to include(
        "kann nicht gelöscht werden, solange Pässe in Wallets installiert sind"
      )
      expect(pass.reload).to be_persisted
    end
  end

  context "callbacks" do
    it "enqueues PassPopulateJob after create" do
      expect { definition.save! }.to have_enqueued_mail.or(
        change { Delayed::Job.where("handler LIKE '%PassPopulateJob%'").count }.by(1)
      )
    end

    it "calls DefinitionChangeHandler after update" do
      definition.save!
      handler = instance_double(Passes::DefinitionChangeHandler, handle_update: nil)
      allow(Passes::DefinitionChangeHandler).to receive(:new).with(definition).and_return(handler)
      definition.update!(background_color: "#123456")
      expect(handler).to have_received(:handle_update)
    end
  end
end
