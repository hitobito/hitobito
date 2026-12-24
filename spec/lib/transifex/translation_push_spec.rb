# frozen_string_literal: true

#  Copyright (c) 2026, Puzzle ITC. This file is part of
#  hitobito and licensed under the Affero General Public License version 3
#  or later. See the COPYING file at the top-level directory or at
#  https://github.com/hitobito/hitobito.

require "spec_helper"
require Rails.root.join("lib", "transifex", "translation_push").to_s

describe Transifex::TranslationPush do
  subject(:push) { described_class.new(api:, out:) }

  let(:out) { StringIO.new }
  let(:resource_id) { "o:hitobito:p:hitobito_generic:r:views" }
  let(:api) do
    double(:api, update: nil,
      string_ids: {"test.plain" => "s-plain", "test.greeting" => "s-greeting",
                   "test.done" => "s-done", "test.people" => "s-people"},
      translations: {"s-plain" => ["t-plain", nil], "s-greeting" => ["t-greeting", nil],
                     "s-done" => ["t-done", {"other" => "Terminé"}], "s-people" => ["t-people", nil]})
  end

  around do |example|
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        system("git init --quiet", exception: true)
        FileUtils.touch("hitobito_generic.gemspec")
        FileUtils.mkdir_p([".tx", "config/locales"])
        File.write(".tx/config", <<~CONFIG)
          [o:hitobito:p:hitobito_generic:r:views]
          file_filter = config/locales/views.generic.<lang>.yml
          source_file = config/locales/views.generic.de.yml
          source_lang = de
        CONFIG
        File.write("config/locales/views.generic.de.yml", <<~YAML)
          de:
            test:
              plain: Speichern
              greeting: Hallo %{name}
              done: Erledigt
              new_key: Neu
              people:
                one: Eine Person
                other: "%{count} Personen"
        YAML
        File.write("config/locales/views.generic.fr.yml", <<~YAML)
          fr:
            test:
              plain: Enregistrer
              greeting: Hallo %{name}
              done: Terminé
              new_key: Nouveau
              unknown: Inconnu
              people:
                one: Une personne
                other: "%{count} personnes"
        YAML
        example.run
      end
    end
  end

  it "collects only real translations that differ from transifex" do
    changes = push.run

    expect(changes.map { |change| [change.language, change.key, change.strings] }).to eq([
      ["fr", "test.plain", {"other" => "Enregistrer"}],
      ["fr", "test.people", {"one" => "Une personne", "other" => "%{count} personnes"}]
    ])
    expect(api).to have_received(:string_ids).with(resource_id)
    expect(api).to have_received(:translations).with(resource_id, "fr")
    expect(api).not_to have_received(:update)
  end

  it "reports keys not yet in transifex" do
    push.run

    expect(out.string).to include("fr test.new_key: key not in Transifex yet")
    expect(push.missing_keys).to eq(["test.new_key"])
  end

  it "does not count languages missing in transifex as missing keys" do
    allow(api).to receive(:translations).and_return({})

    push.run

    expect(out.string).to include("fr test.plain: language not in Transifex yet")
    expect(push.missing_keys).to eq(["test.new_key"])
  end

  context "with since" do
    subject(:push) { described_class.new(api:, out:, since: "HEAD") }

    def commit
      system("git add . && git -c user.name=test -c user.email=test@example.com " \
        "commit --quiet -m locales", exception: true)
    end

    def rewrite(file)
      File.write(file, yield(File.read(file)))
    end

    it "collects only translations changed together with a new or changed source" do
      de = "config/locales/views.generic.de.yml"
      fr = "config/locales/views.generic.fr.yml"
      italian = "config/locales/views.generic.it.yml"
      current = [de, fr].to_h { |file| [file, File.read(file)] }
      # before: plain with an other german text, without new_key and people
      without_new = ->(yaml) { yaml.sub(/^    new_key: .*\n/, "").sub(/^    people:.*\z/m, "") }
      rewrite(de) { |yaml| without_new.call(yaml).sub("Speichern", "Sichern") }
      rewrite(fr) { |yaml| without_new.call(yaml).sub("Enregistrer", "Sichern") }
      File.write(italian, "it:\n  test:\n    plain: Sichern\n")
      commit
      current.each { |file, yaml| File.write(file, yaml) }
      # unchanged source, corrections of existing translations belong into transifex
      rewrite(fr) { |yaml| yaml.sub("Terminé", "Fini") }

      changes = push.run

      # it keeps the old german text of plain, a placeholder
      expect(changes.map { |change| [change.language, change.key] })
        .to eq([%w[fr test.plain], %w[fr test.people]])
      expect(push.missing_keys).to eq(["test.new_key"])
    end

    it "does not call the api without changes of the source" do
      commit

      expect(push.run).to eq([])
      expect(api).not_to have_received(:string_ids)
    end

    it "fails with an unknown commit" do
      expect { described_class.new(api:, out:, since: "unknown").run }
        .to raise_error(ArgumentError, "Unknown commit unknown")
    end
  end

  it "uploads the changes with apply" do
    changes = push.run(apply: true)

    expect(api).to have_received(:update).with(changes)
    expect(changes.map(&:translation_id)).to eq(%w[t-plain t-people])
  end
end
