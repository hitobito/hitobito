# frozen_string_literal: true

#  Copyright (c) 2012-2026, Jungwacht Blauring Schweiz. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require_relative "../transifex/config"

# Translations on Transifex, see Transifex::Config. The tasks run without the
# environment, they only work with files and the Transifex client.
# rubocop:disable Rails/RakeEnvironment
namespace :tx do
  desc "Set up transifex.yml and .tx/config for a new wagon"
  task :init do
    unless Transifex::Config.integration?
      Transifex::Config.write_integration_config
      puts "Link the Transifex GitHub integration in the Transifex project " \
        "#{Transifex::Config.project} after pushing #{Transifex::Config::INTEGRATION_CONFIG}."
    end
    Transifex::Config.write_client_config unless File.exist?(Transifex::Config::CLIENT_CONFIG)
  end

  desc "Update .tx/config and, if present, transifex.yml from the german locale files"
  task :config do
    Transifex::Config.write_integration_config if Transifex::Config.integration?
    Transifex::Config.write_client_config
  end

  desc "Pull the translations from transifex (warns on branches other than master)"
  task :pull do
    Transifex::Config.pull
  end

  namespace :wagon do
    desc "Pull the translations of all wagons from transifex"
    task :pull do
      ENV["CMD"] = Transifex::Config.wagon_pull_command
      Rake::Task["wagon:exec"].invoke
    end
  end
end
# rubocop:enable Rails/RakeEnvironment
