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
  end

  it "uploads the changes with apply" do
    changes = push.run(apply: true)

    expect(api).to have_received(:update).with(changes)
    expect(changes.map(&:translation_id)).to eq(%w[t-plain t-people])
  end
end
