# Transifex-Integration

Die Übersetzungen synchronisiert die
[Transifex-GitHub-Integration](https://help.transifex.com/en/articles/6265125-github-installation-and-configuration)
auf `master` ([ADR-013](../architecture/adr/013_uebersetzungen-und-deployments.md)). Wie das
funktioniert und was Entwickler beachten müssen, steht unter
[Internationalization](../developer/common/i18n.md#transifex). Diese Seite beschreibt, wie ein
neuer Wagon angebunden wird.

## Neuer Wagon

### 1. Transifex-Projekt anlegen

- Name und Slug wie das Gemspec, z.B. `hitobito_pbs`.
- Quellsprache Deutsch (`de`), Zielsprachen wie in `config/settings.yml` des Wagons, allenfalls
  eine deutsche Variante (`de_CH`, `de_DE`).
- Keine Ressourcen hochladen, weder im Web noch mit `tx push`.

### 2. `transifex.yml` und `.tx/config` erstellen

```bash
rake app:tx:init
```

Dazu den Workflow `.github/workflows/push-translations.yml` anlegen, der den gleichnamigen
Workflow des Cores aufruft ([push-translations.yml](../../.github/workflows/push-translations.yml),
Aufruf im Kommentar am Anfang). Er lädt Übersetzungen neuer Keys nach dem Push nach Transifex hoch.

Alle Dateien committen und auf `master` pushen.

Die Übersetzungsdateien (`*.fr.yml` usw.) müssen leer sein oder echte Übersetzungen enthalten,
**keine deutschen Texte** (z.B. aus kopierten `de`-Dateien). Die Integration importiert sie beim
ersten Sync, deutsche Texte gelten danach als übersetzt.

### 3. GitHub

- Die GitHub-App "Transifex Integration" braucht Zugriff auf das Repo: Org Settings → GitHub
  Apps → Transifex Integration → Configure → Repository access.
- Der Service-Account, der die Integration in Transifex verknüpft, braucht Write auf dem Repo.
- Das Org-Secret `TRANSIFEX_TOKEN` (API-Token für den Workflow `push-translations`) muss für das
  Repo freigegeben sein.
- `master` mit dem Ruleset `protected-master` schützen, das die App in der Bypass-Liste hat
  (Script `bin/gh-protect-master` im ops-Repo):

  ```bash
  bin/gh-protect-master <wagon>           # Dry-Run
  bin/gh-protect-master --apply <wagon>   # anwenden
  ```

### 4. Integration in Transifex verknüpfen

Projekt → Settings → Integrations → GitHub → Link repository (als Service-Account):

1. **Select repo:** `hitobito/<repo>`, Branch `master`
2. **Select files:** `transifex.yml`
3. **Sync content:**
   - Schwelle: `1` % `translated`
   - Push translations: **Commit directly**
   - **Add a prefix to the commit message:** `Update translations: `
   - **Add an interval between commits:** `60` Minuten
   - "Receive updates for source files" bleibt aus.

### 5. Kontrolle

- In Transifex gibt es pro Quelldatei genau eine Ressource, mit dem Slug aus `.tx/config`. Hat die
  Integration zusätzliche Ressourcen `<source_file> (master)` angelegt, passten die Slugs nicht:
  diese Ressourcen löschen, die Slugs der bestehenden auf die Werte aus `.tx/config` umbenennen
  (Source content → Ressource → ⋮ → Settings) und die Integration neu verknüpfen.
- Einen Manual Sync auslösen. Die Commits von `transifex-integration[bot]` auf `master` enthalten
  nur Übersetzungsdateien.

## Betrieb

- **Neue oder entfernte Locale-Datei:** `rake tx:config` ausführen.
- **Übersetzungen mit neuen Keys committet:** Die Integration importiert sie nicht. Der Workflow
  `push-translations` lädt sie nach dem Push auf `master` hoch, für Keys mit neuem oder
  geändertem deutschem Text. Schlägt er fehl, erneut ausführen oder von Hand auf `master`:
  `rake tx:push_translations TX_TOKEN=… SINCE=<Commit vor dem Push> APPLY=1`.
- **Quelle versehentlich von einem anderen Branch gepusht** (`tx push -s`): Transifex schickt
  Übersetzungen mit der Struktur dieses Branches nach `master`. Reparatur:
  1. Quelle von `master` neu einlesen: ein Commit auf `master` an der deutschen Locale-Datei.
  2. Verlorene Übersetzungen in Transifex aus den Vorschlägen des Translation Memory übernehmen.
