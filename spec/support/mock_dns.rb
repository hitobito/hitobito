# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

# Answers all DNS lookups from the records of the added mail domains instead of querying a DNS server.
module MockDns
  def self.add_mail_domains(*domains)
    domains.each do |domain|
      records[domain] = [Resolv::DNS::Resource::IN::MX.new(10, Resolv::DNS::Name.create("mail.#{domain}"))]
      records["mail.#{domain}"] = [Resolv::DNS::Resource::IN::A.new("192.0.2.1")]
    end
  end

  def self.records
    @records ||= {}
  end

  def each_resource(name, typeclass, &)
    MockDns.records.fetch(name.to_s.downcase, []).grep(typeclass).each(&)
  end
end

MockDns.add_mail_domains("hitobito.ch", "puzzle.ch", "sender.com", "to.com")
Resolv::DNS.prepend(MockDns)
