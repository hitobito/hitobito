# ADR-013 Entkoppelung von Übersetzungen und Releases

Status: **Entscheid**

Entscheid: **Nutzung der transifex-Integration mit Commits**

Zwischen den Commits liegen höchstens 60 Minuten, das grösste Intervall, das Transifex erlaubt. Der
minimale Übersetzungsgrad ist 1 %. So werden möglichst alle Übersetzungen übernommen und
gleichzeitig zeitlich etwas gruppiert.

## Kontext

Transifex kennt pro Ressource nur einen Stand der deutschen Quelle. Das Release einer neuen Version
und die Pflege der Übersetzungen im Source-Repository gehören nicht zusammen. Die Übersetzungen
sollen unabhängig von Releases und nur mit `master` branch abgeglichen werden.

Transifex bietet dafür eine Integration mit GitHub an. Dabei überwacht Transifex die Quelldateien
und schreibt Übersetzungen als Commits oder als PR (mit einem sprechenden Prefix) zurück.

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

### Synchronisation im Release-Script (bin/release) belassen

#### Vorteile
- Übersetzungen werden auf jeden Fall geholt

#### Nachteile
- Wenn Feature-Branches von Wagons deployed werden, werden Übersetzungen in den master vom Core geschrieben.
- Übersetzungen werden meist erst beim Release geholt
- Jeder Release (auch nur ein Bugfix) holt vielleicht unpassende Übersetzungen, dies kann mit dem Release-Script nicht verhindert werden.

#### Aufwände
- evtl Verwirrung, warum die Übersetzungen geändert haben.

### komplett manuelle Verwaltung der Übersetzungen

#### Vorteile
- komplette Kontrolle über Zeitpunkt und Umfang der Synchronisation

#### Nachteile
- es kann leicht vergessen werden, weil es bisher automatisiert war

#### Aufwände
- vermutlich wird es eine WV-Aufgabe und reduziert damit unser Wartungsbudget

## Umsetzung

Alle Repos mit Übersetzungen sind an die Transifex-GitHub-Integration angebunden
([hitobito#4668](https://github.com/hitobito/hitobito/issues/4668)):

- **Quelle:** Jeder Push auf `master`, der eine deutsche Locale-Datei ändert, wird in Transifex
  importiert. Andere Branches werden ignoriert.
- **Übersetzungen:** Sie kommen als Commits von `transifex-integration[bot]` direkt auf `master`,
  gebündelt im Intervall von 60 Minuten pro Datei, ab einem Übersetzungsgrad von 1 %. Die Dateien
  sind mit `mode: sourceastranslation` vollständig (ADR-010, ADR-011).
- **Übersetzungen im Repo** übernimmt die Integration nicht, der nächste Sync überschreibt sie.
  Übersetzungen werden in Transifex angepasst.
- **Kein `tx push`:** Ein Push der Quelle von einem anderen Stand verändert innert Sekunden die
  Übersetzungen auf `master` und löscht Übersetzungen abweichender Texte. Es gibt keinen Push-Task.
- **Branch-Schutz:** Die App "Transifex Integration" steht in der Bypass-Liste des Rulesets
  `protected-master`, sonst blockieren die Required Status Checks ihre Commits. Die
  Übersetzungs-Commits landen damit ohne vorgängige CI auf `master`.
- **Releases** Synchronisieren keine Übersetzungen mehr, verwenden den locale files direkt.
  ([Releases](../../operator/04_releases.md#übersetzungen)).

Einrichtung eines Repos: [Transifex-Integration](../../operator/06_transifex_integration.md).

## Kommentare/Advice

### codez 2025-12-05

Ich sehe den Mehrwert der PRs durch Transifex nicht. Momentan wird beim Release alles ungeschaut aus
Transifex übernommen. Entsprechend könnten die Changes aus Transifex auch direkt committed werden
(idealerweise nicht jeder einzelne, sondern über einige Stunden zusammengefasst). Auf jeden Fall
würde ich mehr Automatisierung anstreben, und nicht weniger.
