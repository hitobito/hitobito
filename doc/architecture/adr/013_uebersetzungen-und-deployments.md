# ADR-013 Entkoppelung von Übersetzungen und Releases

Status: **Entscheid**

Entscheid: Nutzung der transifex-Integration mit Commits

Aktuell kann maximal ein Abstand von 60 Minuten zwischen den Commit eingestellt werden. Der minimale Übersetzungsgrad ist 1%. Diese Einstellung wählen wir, damit wir bisher möglichst alle Übersetzungen übernommen werden und gleichzeitig eine leichte zeitliche Gruppierung von Übersetzungen stattfindet.

## Kontext

Aktuell werden die Übersetzungen während des Deployment verwaltet. Wir können transifex direkt mit Github verbinden und so Übersetzungen und Releases unabhängig voneinander managen.

Bei einem Integration-Release werden die Quellen hochgeladen und die Übersetzungen geholt. Bei einem Production-Release werden nur Übersetzungen geholt. In beiden Fällen werden die Dateien in git gespeichert und nachher in das Repo gepusht.

Release einer neuen Version und Pflege der Übersetzungen im Source-Repository gehören nicht direkt zusammen.

Eine Option ist, die von Transifex angebotene Integration mit Github zu verwenden. Diese überwacht das jeweils verbundene Repository auf Änderungen an den Quelldateien und importiert diese automatisch. Es wird nur der Hauptintegration-Branch (aktuell `master`) betrachtet. Bei neuen Übersetzungen in Transifex kann ein PR (mit einem sprechenden Prefix) eröffnet werden. Solange dieser nicht gemerged wird, kommen weitere Änderungen auf den gleichen PR.

Es können folgende Aspekte konfiguriert werden:
- zu betrachtende Quelldatei(en) und zu betrachtender Branch
- ob ein PR eröffnet wird oder direkt committed werden soll
- unteres Limit für den Übersetzungsgrad, ab dem eine Datei in den PR aufgenommen werden soll.
- Prefix für den PR

Anpassungen an den Übersetzungen direkt im Sourcecode werden nicht übernommen und müssen wie bisher manuell mit `tx push --translations --all` hochgeladen werden. Änderungen an diesem Ablauf sind nicht Teil dieses ADR.

Die Bindung an Transifex als Übersetzungstool ändert sich nur wenig, es wird nur die Koppelung von Release und Abgleich der Übersetzungsdateien gelockert. Was aktuell passiert, wenn transifex während eines Release nicht verfügbar ist, ist nicht bekannt.

Die Umstellung kann nach und nach gemacht werden, da auch mit der Integration weiterhin transifex die Quelle der Wahrheit für Übersetzungen bleibt. Sobald die Integration mit transifex vorhanden ist, kann das Release-Script angepasst werden.

## Optionen

### Nutzung der transifex-Integration mit PRs

#### Vorteile
- Trennung von Release und Übernahme der Übersetzungen in den Source.
- Nachvollziehbarkeit durch PRs

#### Nachteile
- ein Entwickler muss sich um den PR kümmern
- wenn das Übersetzungslimit zu hoch gewählt wird, können bereits vorhandene Dateien wieder gelöscht werden.

#### Aufwände
- Alle Wagons müssen umgestellt werden
- kann nach und nach passieren

### Nutzung der transifex-Integration mit Commits

#### Vorteile
- Trennung von Release und Übernahme der Übersetzungen in den Source.
- automatische, zeitnahe Übernahme von Übersetzungen
- Nachvollziehbarkeit durch Prefixes in den Commits

#### Nachteile
- Je nach Benutzung von Transifex durch Übersetzer können viele Commits entstehen.

#### Aufwände
- Alle Wagons müssen umgestellt werden
- kann nach und nach passieren

### aktuelle Integration mit bin/release belassen

#### Vorteile
- Übersetzungen werden auf jeden Fall geholt

#### Nachteile
- Wenn Feature-Branches von Wagons deployed werden, werden Übersetzungen in den master vom Core geschrieben.
- Übersetzungen werden meist erst beim Release geholt
- Jeder Release (auch nur ein Bugfix) holt vielleicht unpassende Übersetzungen, dies kann bei der Nutzung der Github Action aktuell nicht verhindert werden.

#### Aufwände
- evtl Verwirrung, warum die Übersetzungen geändert haben.

### komplett manuelle Verwaltung der Übersetzungen

#### Vorteile
- komplette Kontrolle über Zeitpunkt und Umfang der Synchronisation

#### Nachteile
- es kann leicht vergessen werden, weil es bisher automatisiert war

#### Aufwände
- vermutlich wird es eine WV-Aufgabe und reduziert damit unser Wartungsbudget

## Nachtrag: Erkenntnisse aus der Umsetzung (2026-12-17)

Der Entscheid (Integration mit Commits, Intervall max. 60 Minuten, Schwelle 1 %) wurde mit einem
Testrepo und Testprojekt bestätigt ([hitobito#4668](https://github.com/hitobito/hitobito/issues/4668)).
Ergänzend gilt:

- **Branch-Schutz:** Required Status Checks blockieren die direkten Commits der App, Admins
  umgehen sie, die App nicht. Die App "Transifex Integration" wird deshalb in einem
  Repository-Ruleset in die Bypass-Liste aufgenommen. Eine Classic Branch Protection kann keine
  Apps von Status Checks ausnehmen und wird durch ein Ruleset ersetzt. Die Übersetzungs-Commits
  landen damit ohne vorgängige CI auf `master` (wie bisher die Commits des Release-Scripts).
- **Release-Script:** Seit alle Repos umgestellt sind (Dezember 2026), enthält es keine
  Übersetzungen mehr, ebenso die Prepare-Workflows und `bin/package.sh`. Releases von `stable`
  und anderen Branches verändern die Locale-Dateien nicht mehr (Fehler 2.11.7: Pull mit der
  Struktur von `master`).
- **Kein `tx push` neben der Integration:** Ein Push der Quelle von einem anderen Stand führt nach
  Sekunden zu Übersetzungs-Commits mit falscher Struktur auf `master` und löscht Übersetzungen
  abweichender Texte. Es gibt deshalb keinen Rake-Task für den Push mehr.
  `tx:pull` bleibt für Branches ausser `master` (z.B. Hotfix auf `stable`) und warnt dort
  deutlich vor der Struktur von `master`.
- **Download-Modus:** `transifex.yml` setzt `mode: sourceastranslation`, die Dateien sind damit
  vollständig und identisch mit `tx pull --mode sourceastranslation` (ADR-010/011).
- **Weitere Erkenntnisse:** Andere Branches werden ignoriert, Sprachen unter der Schwelle nicht
  gelöscht, Übersetzungen im Repo beim nächsten Sync überschrieben. Die Integration ist nur in der
  Weboberfläche konfigurierbar, und die Org muss Transifex in der OAuth Application Policy
  freigeben.
- **PR-Modus** wurde als Alternative getestet (ein PR für alle Sprachen, Auto-Merge per Workflow
  möglich), aber nicht gewählt: Merge-Aufwand oder zusätzliche Automatisierung, kein Intervall,
  Konflikte blockieren den PR.

Anleitung für die Umstellung eines Repos: [Transifex-Integration](../../operator/06_transifex_integration.md).

## Kommentare/Advice

### codez 2025-12-05

Ich sehe den Mehrwert der PRs durch Transifex nicht. Momentan wird beim Release alles ungeschaut aus Transifex übernommen. Entsprechend könnten die Changes aus Transifex auch direkt committed werden (idealerweise nicht jeder einzelne, sondern über einige Stunden zusammengefasst). Auf jeden Fall würde ich mehr Automatisierung anstreben, und nicht weniger.
