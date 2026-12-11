# Be sure to restart your server when you modify this file.

# Rails' permissions_policy DSL emits the legacy Feature-Policy header, which browsers no longer
# read as Permissions-Policy, so the header is set directly.
#
# Disables browser features the application does not use; fullscreen stays with the same origin.
Rails.application.config.action_dispatch.default_headers["Permissions-Policy"] = [
  "camera=()",
  "gyroscope=()",
  "geolocation=()",
  "microphone=()",
  "payment=()",
  "usb=()",
  "fullscreen=(self)"
].join(", ")
