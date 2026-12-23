# frozen_string_literal: true

#  Copyright (c) 2012-2022, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

source "https://rubygems.org", cooldown: 7

gem "rails", "~> 8.1.4"
gem "wagons"
gem "active_record_distinct_on"
gem "activerecord-nulldb-adapter"
gem "activerecord-session_store"
gem "acts-as-taggable-on"
gem "airbrake"
gem "awesome_nested_set"
gem "aws-sdk-s3", require: false
gem "bcrypt"
gem "bleib"
gem "bootsnap", require: false
gem "cancancan", "3.6.2" # 3.7.0 allows list_available on events for people without roles
gem "caxlsx", "< 4.6.0" # Otherwise generated xlsx files are corrupted, see https://github.com/caxlsx/caxlsx/issues/481
gem "charlock_holmes"
gem "commonmarker"
gem "config"
gem "country_select"
gem "csv-safe"
gem "daemons"
gem "dalli", "~> 3.2.16" # security fixes ship within 3.x; major upgrades are a separate change
gem "delayed_job_active_record"
gem "delayed_job_heartbeat_plugin"
gem "devise"
gem "doorkeeper", "5.9.6" # 5.9.7 finds no OAuth token when both header and query parameter are set
gem "doorkeeper-i18n"
gem "doorkeeper-jwt"
gem "doorkeeper-openid_connect"
gem "draper", "4.0.2" # pinned because of https://github.com/drapergem/draper/pull/933
gem "draper-cancancan"
gem "dry-validation"
gem "epics", ">= 3.0.0.rc1", "< 4" # client for EBICS-connections to banks
gem "faker"
gem "faraday"
gem "gibbon"
gem "globalize"
gem "googleauth" # Used for the google wallet integration
gem "jwt" # Used for signing Google Wallet save URLs
gem "graphiti", "1.13.3"
gem "graphiti-rails"
gem "haml"
gem "http_accept_language"
gem "icalendar"
gem "image_processing"
gem "json"
gem "lograge"
gem "lograge_activejob"
gem "lograge-sql"
gem "magiclabs-userstamp", require: "userstamp"
gem "mail" # add mail here to have it loaded
gem "matrix" # required but removed from stlib since ruby 3.2
gem "mime-types"
gem "net-sftp"
gem "net-ssh", "~> 7.3.10" # security fixes ship within 7.x; major upgrades are a separate change
gem "nokogiri"
gem "oat"
gem "paper_trail"
gem "parallel"
gem "paranoia"
gem "pg"
gem "phonelib"
gem "prawn", "< 2.5" # 2.5 requires ttfunk 1.8, see ttfunk below
gem "prawn-markup"
gem "prawn-table"
gem "prometheus_exporter"
gem "propshaft"
gem "protective"
gem "pry-rails"
gem "puma", "~> 8.2.0" # security fixes ship within 8.x; major upgrades are a separate change
gem "rack-cors"
gem "rack-mini-profiler", require: false
gem "rails-i18n"
gem "rails_autolink"
gem "redcarpet"
gem "redis"
gem "rest-client"
gem "rexml"
gem "rotp"
gem "rqrcode"
gem "rswag-api", "~> 2.13"
gem "rswag-ui", "~> 2.13"
gem "rubyzip"
gem "seed-fu"
gem "simpleidn"
gem "simple_xlsx_reader" # import data from xlsx files (used in some wagons)
gem "sorted_set"
gem "strip_attributes" # strip whitespace of attributes
gem "truemail"
gem "ttfunk", "< 1.8.0" # 1.8.0 embeds some fonts incorrectly, see https://github.com/prawnpdf/prawn/issues/1346
gem "turbo-rails"
gem "validates_by_schema", "~> 0.3.0" # 0.5.1 does not work well with wagons / wagon-migrations
gem "validates_zipcode", "0.5.4" # 0.6.0 rejects zip codes the person import has accepted so far
gem "validates_timeliness"
gem "vcard"
gem "view_component", "~> 4.1"
gem "sentry-ruby"
gem "sentry-rails"
gem "sentry-delayed_job"

# load after others because dependencies
gem "kaminari"
gem "graphiti-openapi", github: "puzzle/graphiti-openapi", tag: "standalone/0.6.8"

gem "active_storage_validations" # validate filesize, dimensions and content-type of uploads

group :development, :test do
  gem "graphiti_spec_helpers"
  gem "rails_sql_prettifier"
  gem "parallel_tests"
  gem "pry-byebug"
  gem "pry-doc" # provides show-source/$ in the pry-console
  gem "rspec-rails"
end

group :development do
  gem "better_errors"
  gem "binding_of_caller"
  gem "bullet"
  gem "hotwire-livereload"
  gem "listen"
  gem "request_profiler"
  gem "rubocop", "1.70.0", require: false # pinned for gem upgrade
  gem "rubocop-rspec", "3.0.2", require: false # pinned for gem upgrade
  gem "spring-commands-rspec"
  gem "standard", "1.44.0", require: false # pinned for gem upgrade
  gem "standard-rails", "1.1.0", require: false # pinned for gem upgrade
end

group :test do
  gem "capybara"
  gem "capybara-screenshot"
  gem "cmdparse"
  gem "database_cleaner"
  gem "fabrication"
  gem "fivemat"
  gem "headless"
  gem "launchy"
  gem "open_api-schema_validator"
  gem "pdf-inspector", require: "pdf/inspector"
  gem "rails-controller-testing"
  gem "rspec-collection_matchers"
  gem "rspec-its"
  gem "selenium-devtools"
  gem "simplecov", require: false
  gem "stackprof"
  gem "test-prof"
  gem "webmock"
end

group :console do
  gem "amazing_print"
  gem "hirb"
  gem "pry-remote"
  gem "pry-stack_explorer"
  gem "wirble"
end

group :metrics do
  gem "annotaterb"
  gem "brakeman"
  gem "ci_reporter_rspec"
  gem "rails-erd"
  gem "ruby-prof"
end

# Include the wagon gems you want attached in Wagonfile.
# Do not check Wagonfile into source control.
#
# To create a Wagonfile suitable for development, run "rake wagon:file"
wagonfile = File.expand_path("Wagonfile", __dir__)
instance_eval(File.read(wagonfile), wagonfile) if File.exist?(wagonfile)
