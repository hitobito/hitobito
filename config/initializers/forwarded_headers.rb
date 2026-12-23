# frozen_string_literal: true

#  Copyright (c) 2026, Hitobito AG. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# Read the client IP from X-Forwarded-For only, ignoring the Forwarded header.
#
# The OpenShift router writes IPv6 clients into Forwarded without the quotes and brackets
# RFC 7239 requires (for=2a02:... instead of for="[2a02:...]"). Rack cannot parse that, and
# since Rails 8.1.4.1 the resulting mismatch with X-Forwarded-For raises
# ActionDispatch::RemoteIp::IpSpoofAttackError on every page for IPv6 clients.
Rack::Request.forwarded_priority = [:x_forwarded]
