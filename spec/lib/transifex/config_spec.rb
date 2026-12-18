# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"
require Rails.root.join("lib", "transifex", "config").to_s

describe Transifex::Config do
  # md5("github#hitobito/hitobito_generic#master#config/locales/models.generic.de.yml")
  let(:models_slug) { "2b81ac84b0ef5ae5028b051dac48309d" }
  let(:views_slug) do
    Digest::MD5.hexdigest("github#hitobito/hitobito_generic#master#config/locales/views.generic.de.yml")
  end

  around do |example|
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        system("git init --quiet", exception: true)
        system("git remote add origin git@github.com:hitobito/hitobito_generic.git", exception: true)
        FileUtils.touch("hitobito_generic.gemspec")
        FileUtils.mkdir_p("config/locales")
        write_locale("models.generic", "de")
        write_locale("models.generic", "fr")
        write_locale("views.generic", "de")
        write_locale("views.generic", "de_CH")
        example.run
      end
    end
  end

  before do
    allow($stdout).to receive(:puts)
    allow(described_class).to receive(:warn)
  end

  def write_locale(resource, locale)
    File.write("config/locales/#{resource}.#{locale}.yml", "# comment\n\n#{locale}:\n  key: value\n")
  end

  def commit_on(branch)
    system("git checkout --quiet -B #{branch}", exception: true)
    system("git -c user.name=test -c user.email=test@example.com " \
           "commit --quiet --allow-empty -m init", exception: true)
  end

  def client_config = File.read(".tx/config")

  describe ".project" do
    it "is the name of the gemspec" do
      expect(described_class.project).to eq("hitobito_generic")
    end

    it "is hitobito without gemspec" do
      FileUtils.rm("hitobito_generic.gemspec")

      expect(described_class.project).to eq("hitobito")
    end
  end

  describe ".source_files" do
    it "returns the german locale files" do
      expect(described_class.source_files).to eq([
        "config/locales/models.generic.de.yml",
        "config/locales/views.generic.de.yml"
      ])
    end

    it "skips german named files with another root key" do
      File.write("config/locales/views.generic.de.yml", "fr:\n  key: valeur\n")

      expect(described_class.source_files).to eq(["config/locales/models.generic.de.yml"])
      expect(described_class).to have_received(:warn).with(/views\.generic\.de\.yml/)
    end
  end

  describe ".write_integration_config" do
    it "writes a filter for every german locale file" do
      described_class.write_integration_config

      expect(YAML.safe_load_file("transifex.yml")["filters"]).to eq([
        {
          "filter_type" => "file", "file_format" => "YML", "source_language" => "de",
          "source_file" => "config/locales/models.generic.de.yml",
          "translation_files_expression" => "config/locales/models.generic.<lang>.yml",
          "mode" => "sourceastranslation"
        },
        {
          "filter_type" => "file", "file_format" => "YML", "source_language" => "de",
          "source_file" => "config/locales/views.generic.de.yml",
          "translation_files_expression" => "config/locales/views.generic.<lang>.yml",
          "mode" => "sourceastranslation"
        }
      ])
    end
  end

  describe ".write_client_config" do
    it "writes the slugs of the integration" do
      described_class.write_client_config

      expect(client_config).to eq(<<~CONFIG)
        [main]
        host = https://www.transifex.com
        type = YML

        [o:hitobito:p:hitobito_generic:r:#{models_slug}]
        file_filter = config/locales/models.generic.<lang>.yml
        source_file = config/locales/models.generic.de.yml
        source_lang = de

        [o:hitobito:p:hitobito_generic:r:#{views_slug}]
        file_filter = config/locales/views.generic.<lang>.yml
        source_file = config/locales/views.generic.de.yml
        source_lang = de
      CONFIG
    end

    it "keeps existing slugs, adds new and drops removed source files" do
      FileUtils.mkdir_p(".tx")
      File.write(".tx/config", <<~CONFIG)
        [main]
        host = https://www.transifex.com

        [hitobito_generic.models-generic]
        file_filter = config/locales/models.generic.<lang>.yml
        source_file  = config/locales/models.generic.de.yml
        source_lang = de

        [o:hitobito:p:hitobito_generic:r:removed]
        file_filter = config/locales/removed.generic.<lang>.yml
        source_file = config/locales/removed.generic.de.yml
        source_lang = de
      CONFIG

      described_class.write_client_config

      expect(client_config).to include("[o:hitobito:p:hitobito_generic:r:models-generic]")
      expect(client_config).to include("[o:hitobito:p:hitobito_generic:r:#{views_slug}]")
      expect(client_config).not_to include("removed")
    end
  end

  describe ".pull" do
    before do
      described_class.write_client_config
      allow(described_class).to receive(:system)
    end

    it "pulls without warning on master" do
      commit_on("master")

      described_class.pull

      expect(described_class).to have_received(:system)
        .with("tx pull -f --mode sourceastranslation", exception: true)
      expect(described_class).not_to have_received(:warn)
    end

    it "warns about the structure of master on other branches" do
      commit_on("stable")

      described_class.pull

      expect(described_class).to have_received(:warn)
        .with(/pulling translations on branch stable.*MISSING/m)
      expect(described_class).to have_received(:system)
    end
  end

  describe ".wagon_pull_command" do
    let(:bin) { Pathname.new(Dir.pwd).join("bin") }

    before do
      bin.mkpath
      bin.join("tx").write("#!/bin/sh\necho \"tx $*\"\n")
      bin.join("tx").chmod(0o755)
      FileUtils.mkdir_p(".tx")
      FileUtils.touch(".tx/config")
    end

    def run_in_wagon(branch)
      commit_on(branch)
      command = "PATH=#{bin}:$PATH; #{described_class.wagon_pull_command}"
      IO.popen(["sh", "-c", command], err: [:child, :out], &:read)
    end

    it "pulls without warning on master" do
      expect(run_in_wagon("master")).to eq("tx pull -f --mode sourceastranslation\n")
    end

    it "warns on other branches" do
      output = run_in_wagon("stable")

      expect(output).to include("pulling translations on branch stable, not on master")
      expect(output).to include("\e[1;97;41m")
      expect(output).to end_with("tx pull -f --mode sourceastranslation\n")
    end
  end
end
