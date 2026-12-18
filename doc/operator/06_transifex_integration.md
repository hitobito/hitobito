# Transifex-GitHub-Integration

Die Übersetzungen werden von der
[Transifex-GitHub-Integration](https://help.transifex.com/en/articles/6265125-github-installation-and-configuration)
synchronisiert, nicht mehr beim Release
([ADR-013](../architecture/adr/013_uebersetzungen-und-deployments.md)). Diese
Seite beschreibt, wie die Integration funktioniert und wie ein neuer Wagon
angebunden wird. Die Regeln für Entwickler stehen unter
[Internationalization](../developer/common/i18n.md#transifex).

## Funktionsweise

- **GitHub → Transifex (Quelle):** Jeder Commit auf `master`, der eine deutsche
  Locale-Datei ändert, wird innert Sekunden in Transifex importiert. Ebenso beim
  Speichern der Integrations-Einstellungen in Transifex. Andere Branches und PRs
  werden ignoriert.
- **Transifex → GitHub (Übersetzungen):** Geänderte Übersetzungen kommen als
  Commit von `transifex-integration[bot]` direkt auf `master`, ein Commit pro
  Ressource und Sprache. Änderungen innerhalb des eingestellten Intervalls
  (max. 60 Minuten) werden gebündelt. Die Dateien sind vollständig:
  unübersetzte Keys stehen mit dem deutschen Text drin
  (`mode: sourceastranslation`, ADR-010/011).
- **Strukturänderungen:** Neue Keys erscheinen in allen Sprachen, entfernte
  verschwinden. Übersetzungen umformulierter Texte und geänderter Platzhalter
  werden verworfen, bleiben aber als Vorschläge im Translation Memory.
- Ein Sync schickt den **in Transifex gespeicherten** Stand der Quelle, er holt
  die Quelle vorher nicht aus dem Repo.
- Sprachen unter der Schwelle (1 %) werden nicht angelegt, vorhandene Dateien
  aber auch nicht gelöscht.

## Einmalige Einrichtung (Organisation)

- **Third-party application access policy:** Die Org `hitobito` lässt nur
  freigegebene OAuth-Apps zu. Transifex muss von einem Org-Owner unter
  Settings → Third-party access → OAuth application policy freigegeben werden.
  Ohne Freigabe bleibt die Repo-Auswahl in Transifex leer.
- **GitHub-App "Transifex Integration"** (App-ID `18568`) in der Org
  installieren und für die Repos freigeben. Steht sie auf "Only select
  repositories", jedes neue Repo dort hinzufügen.
- **Service-Account** verknüpft die Integration in Transifex und ist
  "integration owner" (erhält die Health-Mails). Er braucht mindestens Write auf
  den Repos. Die Commits macht die App, nicht der Service-Account.

## Neuer Wagon

Alle bestehenden Repos sind angebunden. Bei einem neuen Wagon gibt es in
Transifex noch keine Ressourcen. Die Integration legt sie beim ersten Sync an.

### 1. Transifex-Projekt anlegen

- Name und Slug wie das Gemspec, z.B. `hitobito_pbs`. `rake tx:init` verwendet
  ihn als Projekt in `.tx/config`.
- Quellsprache Deutsch (`de`), Zielsprachen wie in `config/settings.yml` des
  Wagons, allenfalls eine deutsche Variante (`de_CH`, `de_DE`, siehe
  [Wagons](../architecture/wagons/README.md)).
- Keine Ressourcen hochladen, weder im Web noch mit `tx push`.

### 2. `transifex.yml` und `.tx/config` erstellen

```bash
rake app:tx:init    # im Core: rake tx:init
```

Der Task schreibt `transifex.yml` mit einem Filter pro deutscher Locale-Datei
(`mode: sourceastranslation`) und `.tx/config` mit den Slugs, unter denen die
Integration die Ressourcen anlegt:

```
md5("github#<owner>/<repo>#master#<source_file>")
```

Beide Dateien committen und auf `master` pushen.

Die Übersetzungsdateien (`*.fr.yml` usw.) müssen leer sein oder echte
Übersetzungen enthalten. Sie dürfen **keine deutschen Texte** enthalten, z.B.
aus kopierten `de`-Dateien oder aus `tx pull --mode sourceastranslation`. Beim
ersten Sync importiert die Integration die Übersetzungsdateien aus dem Repo für
jede Sprache, die in Transifex noch keine Übersetzungen hat. Deutsche Texte
gelten danach als übersetzt, und die Übersetzer sehen diese Keys nicht mehr.

### 3. GitHub: Zugriff und Branch-Schutz

- **App:** Die GitHub-App "Transifex Integration" braucht Zugriff auf das
  Repo: Org Settings → GitHub Apps → Transifex Integration → Configure →
  Repository access. Steht sie auf "Only select repositories", das Repo dort
  hinzufügen.
- **Service-Account:** Er braucht Write auf dem Repo.
- **Branch-Schutz:** Required Status Checks blockieren die direkten Commits der
  App (`required status check "…" is expected`). Admins umgehen die Checks, die
  App nicht. `master` wird deshalb mit dem Repository-Ruleset
  `protected-master` geschützt, das die App in der Bypass-Liste hat. Eine
  Classic Branch Protection kann keine Apps ausnehmen. Das Ruleset setzt das
  Script `bin/gh-protect-master` im ops-Repo. Der Soll-Zustand (Checks,
  Bypass-Liste) ist dort in `github/rulesets/protected-master.json` gepflegt:

  ```bash
  bin/gh-protect-master <wagon>           # Dry-Run
  bin/gh-protect-master --apply <wagon>   # anwenden
  ```

  Das Ruleset lässt sich erst speichern, wenn die App Zugriff auf das Repo hat.
  Bei privaten Repos setzt GitHub den Branch-Schutz erst ab dem Plan GitHub
  Team durch.

### 4. Integration in Transifex verknüpfen

Projekt → Settings → Integrations → GitHub → Link repository (als
Service-Account). Der Assistent hat drei Schritte:

1. **Select repo:** Repository `hitobito/<repo>`, Branch `master`
2. **Select files:** Konfiguration `transifex.yml`
3. **Sync content:**
   - Schwelle: `1` % `translated`
   - "How would you like Transifex to push translations to GitHub?":
     **Commit directly**
   - Darunter folgen die optionalen Einstellungen. Je nach Fenstergrösse muss
     man dafür im Dialog nach unten scrollen:
     - **Add a prefix to the commit message:** aktivieren, z.B.
       `Update translations: `
     - **Add an interval between commits:** aktivieren, `60` Minuten. Das
       Intervall gilt pro Datei.
     - "Receive updates for source files" bleibt aus.

Die Einstellungen einer bestehenden Verknüpfung ändert man unter "…" →
"Edit settings" (Dialog "Update Link Settings", Knopf "Update Settings").

Die Integration ist nur in der Web-Oberfläche konfigurierbar, die
Transifex-API bietet dafür nichts.

### 5. Kontrolle

- In Transifex gibt es pro Quelldatei genau eine Ressource, mit dem Slug aus
  `.tx/config`.
- Den ersten Sync von Hand auslösen (Manual Sync). Danach die Commits von
  `transifex-integration[bot]` auf `master` prüfen: Sie enthalten nur
  Übersetzungsdateien.

Ressourcen und Übersetzungsstand eines Projekts anzeigen (Transifex-API-Token
nötig):

```bash
curl -sSg -H "Authorization: Bearer $TX_TOKEN" \
  "https://rest.api.transifex.com/resource_language_stats?filter[project]=o:hitobito:p:<projekt>" \
  | jq -r '.data[] | [.id, .attributes.translated_strings, .attributes.total_strings] | @tsv'
```

### Sonderfall: Projekt hat schon Ressourcen

Findet die Integration keine Ressource mit ihrem Slug, legt sie eine neue an
(`<source_file> (master)`). Sie importiert dann die Übersetzungsdateien aus dem
Repo, samt den deutschen Platzhaltern. Gibt es im Projekt schon Ressourcen mit
anderen Slugs, z.B. weil sie früher mit `tx push` hochgeladen wurden, deshalb
**vor dem Verknüpfen** ihre Slugs auf die Werte aus `.tx/config` umbenennen. Im
Web geht das unter Source content → Ressource → ⋮ → Settings → Slug, per API
so:

```bash
id=o:hitobito:p:<projekt>:r:<alter-slug>
curl -sSg -X PATCH -H "Authorization: Bearer $TX_TOKEN" \
  -H "Content-Type: application/vnd.api+json" "https://rest.api.transifex.com/resources/$id" \
  -d "{\"data\":{\"type\":\"resources\",\"id\":\"$id\",\"attributes\":{\"slug\":\"<neuer-slug>\"}}}"
```

Das Attribut `slug` ist in der API-Doku nicht beschrieben, funktioniert aber.
Hat die Integration bereits neue Ressourcen angelegt, so vorgehen:

1. Die neuen Ressourcen löschen.
2. Die Slugs der bestehenden Ressourcen umbenennen.
3. Die Integration entfernen und neu konfigurieren. Speichern allein genügt
   nicht.

## Betrieb

- **Neue oder entfernte Locale-Datei:** `rake tx:config` ausführen, das
  aktualisiert `transifex.yml` und `.tx/config`.
- **Übersetzungen im Repo geändert oder mit neuen Keys committet:** Die
  Integration importiert sie nicht, der nächste Sync überschreibt sie mit dem
  deutschen Text. Korrekturen gehören in Transifex, oder sie werden auf
  `master` mit `rake tx:push_translations TX_TOKEN=… APPLY=1` hochgeladen,
  bevor die Integration das nächste Mal synchronisiert.
- **Quelle von einem anderen Branch gepusht** (`tx push -s`): Transifex schickt
  nach Sekunden Übersetzungen mit der Struktur dieses Branches nach `master`,
  und Übersetzungen abweichender Texte gehen verloren. Reparatur:
  1. Quelle von `master` neu einlesen: einen Commit auf `master` an der
     deutschen Locale-Datei, oder die Integrations-Einstellungen speichern
     (laut Transifex-Doku, nicht getestet).
  2. Verlorene Übersetzungen in Transifex aus den Vorschlägen des Translation
     Memory übernehmen.
- **PR-Modus** (falls statt Commits verwendet): Transifex rebased nicht. Bei
  einem Konflikt den PR schliessen, den Branch löschen und einen Manual Sync
  auslösen.

## Hintergrund

- [hitobito#4668](https://github.com/hitobito/hitobito/issues/4668)
- Tests vom 17.12.2026 mit dem Testrepo
  [`hitobito/tx-integration-test`](https://github.com/hitobito/tx-integration-test)
