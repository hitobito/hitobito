# Be sure to restart your server when you modify this file.

# Define an application-wide content security policy.
# See the Securing Rails Applications Guide for more information:
# https://guides.rubyonrails.org/security.html#content-security-policy-header
#
# Violations are only reported by default. Set RAILS_CSP_ENFORCE=true to block them.
# Violations are sent to SENTRY_CSP_ENDPOINT (the GlitchTip/Sentry security endpoint) if set.
Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self, :https
    policy.base_uri :self
    policy.font_src :self, :https, :data
    policy.img_src :self, :https, :data, :blob
    policy.object_src :none
    policy.script_src :self
    # Inline styles are used in views and by JavaScript components; a nonce would disable them.
    policy.style_src :self, :unsafe_inline
    policy.connect_src :self, :https
    policy.form_action :self, :https
    policy.frame_ancestors :self
    csp_endpoint = ENV["SENTRY_CSP_ENDPOINT"]
    policy.report_uri csp_endpoint if csp_endpoint.present?
  end

  # Turbo swaps page bodies without reloading the document, so the nonce must stay the same
  # within a session: the document's policy keeps the nonce of the first response.
  config.content_security_policy_nonce_generator = lambda do |request|
    request.session[:csp_nonce] ||= SecureRandom.base64(16)
  end
  config.content_security_policy_nonce_directives = %w[script-src]
  config.content_security_policy_nonce_auto = true

  enforce = %w[true yes 1].include?(ENV["RAILS_CSP_ENFORCE"])
  config.content_security_policy_report_only = !enforce
end
