#  Copyright (c) 2017-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"

describe InvoiceConfigsController do
  let(:group) { groups(:bottom_layer_one) }
  let(:person) { people(:bottom_member) }
  let(:entry) { invoice_configs(:bottom_layer_one) }

  before { sign_in(person) }

  context "authorization" do
    it "may show when person has finance permission on layer group" do
      get :show, params: {group_id: group.id, id: entry.id}
      expect(response).to be_successful
    end

    it "may edit when person has finance permission on layer group" do
      get :edit, params: {group_id: group.id, id: entry.id}
      expect(response).to be_successful
    end

    it "may not show when person has finance permission on layer group" do
      expect do
        get :show, params: {group_id: groups(:top_layer).id, id: invoice_configs(:top_layer).id}
      end.to raise_error(CanCan::AccessDenied)
    end

    it "may not edit when person has finance permission on layer group" do
      expect do
        get :edit, params: {group_id: groups(:top_layer).id, id: invoice_configs(:top_layer).id}
      end.to raise_error(CanCan::AccessDenied)
    end
  end

  context "GET edit" do
    it "initializes 3 valid payment reminder configs if none are set" do
      get :edit, params: {group_id: group.id, id: entry.id}
      expect(assigns(:invoice_config).payment_reminder_configs).to have(3).items
      assigns(:invoice_config).payment_reminder_configs.each do |config|
        expect(config).to be_valid
      end
    end

    it "initializes 2.5 and 3.0 payment provider configs per provider if none is present" do
      configured_payment_providers = Settings.payment_providers
      expect(configured_payment_providers.size).to be_positive

      get :edit, params: {group_id: group.id, id: entry.id}

      configs = assigns(:invoice_config).payment_provider_configs
      expect(configs.size).to eq(configured_payment_providers.size * 2)
      expect(configs.map(&:payment_provider).uniq.sort)
        .to eq(configured_payment_providers.map(&:name).sort)

      configs.each { |config| expect(config).to be_valid }

      configured_payment_providers.each do |provider|
        provider_configs = configs.select { |config| config.payment_provider == provider.name }
        expect(provider_configs.map(&:legacy_25_ebics)).to contain_exactly(false, true)
      end
    end

    it "initializes only the 3.0 payment provider config if legacy_ebics_25 is disabled" do
      allow(Settings.invoices.ebics.legacy_ebics_25).to receive(:enabled).and_return(false)

      get :edit, params: {group_id: group.id, id: entry.id}

      raiffeisen_configs = assigns(:invoice_config).payment_provider_configs
        .select { |config| config.payment_provider == "raiffeisen" }

      expect(raiffeisen_configs.size).to eq(1)
      expect(raiffeisen_configs.first.legacy_25_ebics).to eq(false)
    end

    it "initializes only the 2.5 payment provider config if ebics_30 is disabled" do
      allow(Settings.invoices.ebics.ebics_30).to receive(:enabled).and_return(false)

      get :edit, params: {group_id: group.id, id: entry.id}

      raiffeisen_configs = assigns(:invoice_config).payment_provider_configs
        .select { |config| config.payment_provider == "raiffeisen" }

      expect(raiffeisen_configs.size).to eq(1)
      expect(raiffeisen_configs.first.legacy_25_ebics).to eq(true)
    end

    it "initializes only the 2.5 payment provider config if ebics_30 and legacy_ebics_25 " \
      "are both disabled" do
      allow(Settings.invoices.ebics.ebics_30).to receive(:enabled).and_return(false)
      allow(Settings.invoices.ebics.legacy_ebics_25).to receive(:enabled).and_return(false)

      get :edit, params: {group_id: group.id, id: entry.id}

      raiffeisen_configs = assigns(:invoice_config).payment_provider_configs
        .select { |config| config.payment_provider == "raiffeisen" }

      expect(raiffeisen_configs.size).to eq(1)
      expect(raiffeisen_configs.first.legacy_25_ebics).to eq(true)
    end

    describe "rendering view" do
      render_views
      let(:dom) { Capybara::Node::Simple.new(response.body) }

      it "shows payment slip selection and payment provider tab" do
        get :edit, params: {group_id: group.id, id: entry.id}

        expect(dom).to have_select("invoice_config_payment_slip")
        expect(dom).to have_link("Zahlungsschnittstellen", href: "#payment_provider_configs")
        expect(dom).to have_css("#payment_provider_configs")
      end

      it "hides payment slip selection if only one payment slip is available" do
        allow(InvoiceConfig).to receive(:payment_slips).and_return(%w[no_ps])

        get :edit, params: {group_id: group.id, id: entry.id}

        expect(dom).not_to have_select("invoice_config_payment_slip")
      end

      it "hides payment provider tab if no payment providers are configured" do
        allow(Settings).to receive(:payment_providers).and_return([])

        get :edit, params: {group_id: group.id, id: entry.id}

        expect(dom).not_to have_link("Zahlungsschnittstellen", href: "#payment_provider_configs")
        expect(dom).not_to have_css("#payment_provider_configs")
      end

      it "hides prices including vat setting if the feature is disabled" do
        get :edit, params: {group_id: group.id, id: entry.id}

        expect(dom).not_to have_field("invoice_config_prices_include_vat")
      end

      it "shows prices including vat setting if the feature is enabled" do
        allow(Settings.invoices.prices_include_vat).to receive(:enabled).and_return(true)

        get :edit, params: {group_id: group.id, id: entry.id}

        expect(dom).to have_field("invoice_config_prices_include_vat")
      end
    end
  end

  context "PATCH update" do
    it "creates 3 payment reminder configs" do
      attrs = 1.upto(3).collect do |level|
        [level.to_s, {title: level, level: level, text: level, due_days: level}]
      end.to_h

      expect do
        patch :update, params: {group_id: group.id, invoice_config: {
          payment_reminder_configs_attributes: attrs
        }}
      end.to change { entry.reload.payment_reminder_configs.size }.by(3)
    end

    it "enables prices including vat" do
      expect do
        patch :update, params: {group_id: group.id, invoice_config: {prices_include_vat: "1"}}
      end.to change { entry.reload.prices_include_vat }.from(false).to(true)
    end

    it "creates a payment provider config but does not setup ebics if required values are not present" do
      attrs = {0 => {payment_provider: "raiffeisen"}}

      expect(PaymentProvider).to_not receive(:new)

      expect do
        patch :update, params: {group_id: group.id, invoice_config: {
          payment_provider_configs_attributes: attrs
        }}
      end.to change { entry.reload.payment_provider_configs.size }.by(1)
    end

    it "creates a payment provider config and sets up ebics if required values are present" do
      attrs = {0 => {payment_provider: "raiffeisen",
                     password: "password",
                     partner_identifier: "EPF0002",
                     user_identifier: "ACE2004"}}

      provider = double

      expect(PaymentProvider).to receive(:new).and_return(provider)
      expect(provider).to receive(:initial_setup).exactly(:once)
      expect(provider).to receive(:INI).exactly(:once)
      expect(provider).to receive(:HIA).exactly(:once)

      expect do
        patch :update, params: {group_id: group.id, id: entry.id, invoice_config: {
          payment_provider_configs_attributes: attrs
        }}
      end.to change { entry.reload.payment_provider_configs.size }.by(1)
    end

    it "sets flash message on ebics initialization error" do
      attrs = {0 => {payment_provider: "raiffeisen",
                     password: "password",
                     partner_identifier: "EPF0002",
                     user_identifier: "ACE2004"}}

      provider = double

      expect(PaymentProvider).to receive(:new).and_return(provider)
      expect(provider).to receive(:initial_setup).exactly(:once)
      expect(provider).to receive(:INI).exactly(:once)
      expect(provider).to receive(:HIA).exactly(:once).and_raise(Ebics::Error::TechnicalError.new("091002"))

      expect do
        patch :update, params: {group_id: group.id, id: entry.id, invoice_config: {
          payment_provider_configs_attributes: attrs
        }}
      end.to change { entry.reload.payment_provider_configs.size }.by(1)
      expect(flash[:alert]).to match(/Einrichten der Zahlungsschnittstelle Raiffeisen Schweiz ist fehlgeschlagen/)
    end

    it "updates reference_prefix" do
      patch :update, params: {group_id: group.id, invoice_config: {
        reference_prefix: 123456
      }}
      expect(group.invoice_config.reload.reference_prefix).to eq 123456
    end

    it "creates a custom content in invoice config context" do
      custom_contents(:content_invoice_notification).update!(placeholders_required: nil)
      expect do
        patch :update, params: {group_id: group.id, invoice_config: {
          custom_content_attributes: {
            subject: "Custom Content Subject",
            body: "aaa",
            _destroy: false
          }
        }}
      end.to change { CustomContent.in_context(group.invoice_config).count }.by(1)

      content = group.invoice_config.reload.custom_content
      expect(content.subject).to eq "Custom Content Subject"
      expect(content.placeholders_list.size).to eq(7)
    end

    it "creates empty custom content in invoice config context" do
      custom_contents(:content_invoice_notification).update!(placeholders_required: nil)
      expect do
        patch :update, params: {group_id: group.id, invoice_config: {
          custom_content_attributes: {
            subject: "",
            body: "",
            _destroy: false
          }
        }}
      end.to change { CustomContent.in_context(group.invoice_config).count }.by(1)

      content = group.invoice_config.reload.custom_content
      expect(content.subject).to be_nil
      expect(content.body).to be_nil
      expect(content.placeholders_list.size).to eq(7)
    end

    it "copies placeholders from global custom content into invoice config context" do
      template = custom_contents(:content_invoice_notification)
      template.update!(placeholders_required: "invoice-number", subject: "{invoice-number}")

      patch :update, params: {group_id: group.id, invoice_config: {
        custom_content_attributes: {
          subject: "Rechnung {invoice-number}",
          body: "aaa",
          _destroy: false
        }
      }}

      content = group.invoice_config.reload.custom_content
      expect(content.placeholders_required).to eq "invoice-number"
      expect(content.placeholders_optional).to eq template.placeholders_optional
    end

    it "edits custom content in invoice config context" do
      context_custom_content = Fabricate(:custom_content, context: group.invoice_config)

      patch :update, params: {group_id: group.id, invoice_config: {
        custom_content_attributes: {
          id: context_custom_content.id,
          subject: "Edited subject",
          body: "Edited body",
          _destroy: false
        }
      }}

      expect(response).to have_http_status(303)

      context_custom_content.reload

      expect(group.invoice_config.reload.custom_content).to eq(context_custom_content)
      expect(context_custom_content.subject).to eq("Edited subject")
      expect(context_custom_content.body.body.to_plain_text).to match("Edited body")
    end

    it "destroys custom content in invoice config context" do
      context_custom_content = Fabricate(:custom_content, context: group.invoice_config)
      patch :update, params: {group_id: group.id, invoice_config: {
        custom_content_attributes: {
          id: context_custom_content.id,
          subject: "Custom Content Subject",
          body: "aaa",
          _destroy: true
        }
      }}
      expect(group.invoice_config.reload.custom_content).to be_nil
    end
  end
end
