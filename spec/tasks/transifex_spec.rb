# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"
require "rake"

# The logic is tested in spec/lib/transifex/config_spec.rb
describe "tasks/transifex" do
  # rspec does not load rake tasks
  Rake.application.rake_require("tasks/transifex", [Rails.root.join("lib").to_s])

  let(:config) { Transifex::Config }

  around do |example|
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) { example.run }
    end
  end

  before do
    %w[tx:init tx:config tx:pull].each { |task| Rake::Task[task].reenable }
    allow($stdout).to receive(:puts)
    allow(config).to receive(:write_integration_config)
    allow(config).to receive(:write_client_config)
  end

  def create(file)
    FileUtils.mkdir_p(File.dirname(file))
    FileUtils.touch(file)
  end

  describe "tx:init" do
    subject(:init) { Rake::Task["tx:init"].invoke }

    it "writes transifex.yml and .tx/config" do
      init

      expect(config).to have_received(:write_integration_config)
      expect(config).to have_received(:write_client_config)
    end

    it "keeps existing files" do
      create("transifex.yml")
      create(".tx/config")

      init

      expect(config).not_to have_received(:write_integration_config)
      expect(config).not_to have_received(:write_client_config)
    end
  end

  describe "tx:config" do
    subject(:update) { Rake::Task["tx:config"].invoke }

    it "only writes .tx/config without the integration" do
      update

      expect(config).not_to have_received(:write_integration_config)
      expect(config).to have_received(:write_client_config)
    end

    it "updates transifex.yml with the integration" do
      create("transifex.yml")

      update

      expect(config).to have_received(:write_integration_config)
      expect(config).to have_received(:write_client_config)
    end
  end

  describe "tx:pull" do
    it "pulls with the transifex client" do
      allow(config).to receive(:pull)

      Rake::Task["tx:pull"].invoke

      expect(config).to have_received(:pull)
    end
  end
end
