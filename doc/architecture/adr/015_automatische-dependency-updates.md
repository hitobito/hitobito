# ADR-015 Automatische Dependency-Updates mit Renovate

Status: **Vorschlag**

Entscheid: **Offen**

Vorschlag: **Renovate bündelt Minor- und Patch-Updates von Gems und JS-Paketen wöchentlich und
merged sie, sobald alle Required Checks inklusive Wagon-Tests grün sind. Major-Updates werden von
Hand gemerged.**

Die Konfiguration liegt in [.github/renovate.json](../../../.github/renovate.json).

## Kontext

- Dependabot öffnet pro Sicherheitslücke einen PR, diese bleiben oft wochenlang offen und veralten.
- Übrige Updates passieren nur von Hand, die Sprünge werden dadurch grösser.
- Die Required Checks auf `master` umfassen die Tests aller Wagons.

## Optionen

### Renovate mit gebündelten Updates und Automerge (vorgeschlagen)

- ➕ Minor- und Patch-Updates von Bundler und npm laufen wöchentlich über einen Branch, ein
  Wagon-Testlauf pro Woche statt einer pro Gem.
- ➕ Renovate aktualisiert nur innerhalb der Constraints im `Gemfile` und lässt exakte
  npm-Versionen stehen. Ein Pin sperrt ein Gem, der Grund steht als Kommentar daneben.
- ➕ Lockfile-Maintenance aktualisiert monatlich auch transitive Dependencies.
- ➕ Security-Fixes kommen jede Nacht, auch über einen Pin hinweg, Minor und Patch werden
  automatisch gemerged.
- ➕ Neue Versionen erst nach 7 Tagen, um zurückgezogene oder kompromittierte Releases abzufangen.
- ➖ Updates landen ohne Review auf `master`.
- ➖ Major-Updates erscheinen im Dependency Dashboard und brauchen weiterhin Handarbeit. Bei
  gepinnten Gems und exakten npm-Versionen erscheinen sie gar nicht.
- ➖ Die Lockfile-Maintenance hält den Cooldown nicht ein und bringt auch Majors transitiver
  Dependencies, ihr PR braucht ein Review.
- ➖ Advisories, die nur im Repo eines Gems publiziert sind und nicht in der GitHub Advisory
  Database, melden weder Dependabot noch Renovate.
- ➖ Brakeman braucht eine eigene Regel und wird jede Nacht aktualisiert, weil der
  Security-Check die neueste Version verlangt.

### Dependabot mit gruppierten Updates

- ➕ Bereits für Alerts im Einsatz.
- ➖ Merged nicht selbst, Automerge bräuchte einen zusätzlichen Workflow.

### Renovate und Dependabot gleichzeitig

- ➖ Beide Bots öffnen PRs für dieselben Gems, das gibt doppelte PRs und Konflikte.

### Weiterhin von Hand aktualisieren, mit nächtlichem Audit

- ➕ Kein Update ohne Review.
- ➖ Der Audit findet Probleme nur, die Updates bleiben Handarbeit. In #4727 verworfen.

## Gems in Wagons

Wagons committen kein `Gemfile.lock`, ihre zusätzlichen Gems stehen nur im Gemspec. Beim
Image-Build und in der Wagon-CI werden sie neu aufgelöst, auf die neueste Version, die der
Gemspec-Constraint und das `Gemfile.lock` des Cores erlauben. Sie folgen damit ohne Renovate den
neuen Versionen. Enge Constraints wie `~> 3.4.2` lassen nur Patch-Updates zu.

Dependabot sieht in den Wagons nur die Versionsbereiche aus dem Gemspec und meldet dafür keine
Sicherheitslücken. Die Composition-Repos erzeugen aus dem aufgelösten `Gemfile.lock` ein SBOM und
senden es an [Dependency-Track](https://deptrack.ocp.cloudscale.puzzle.ch/). Dort werden
Sicherheitslücken in Wagon-Gems sichtbar.

## Konsequenzen

- Updates landen ohne Review auf `master`, was die Specs nicht abdecken, fällt erst auf
  Integration auf.
- Dependabot bleibt für Alerts aktiv, Dependabot Security Updates werden deaktiviert.
- Renovate erstellt und aktualisiert Pull Requests nur nachts, höchstens drei gleichzeitig, damit
  die Wagon-Tests tagsüber keine Runner belegen.
- Renovate läuft als gehostete App von Mend mit Schreibrechten auf das Repo. Logs der Läufe:
  https://developer.mend.io/github/hitobito/hitobito

## Kommentare/Advice

### References

- https://docs.renovatebot.com/key-concepts/automerge/
- https://docs.renovatebot.com/key-concepts/dependency-dashboard/
- https://docs.renovatebot.com/configuration-options/#minimumreleaseage
- https://developer.mend.io/github/hitobito/hitobito
- #4621
