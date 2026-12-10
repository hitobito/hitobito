# ADR-014 Biome, Stylelint & Prettier

Status: **Entscheid**

Entscheid: **JavaScript wird mit Biome gelintet und formatiert, SCSS mit Stylelint gelintet und mit Prettier formatiert.**

Die Konfiguration liegt in [biome.json](../../../biome.json) und
[.stylelintrc.json](../../../.stylelintrc.json). Entwickler integrieren beide Tools in ihre IDE,
damit Linting und Formatierung beim Speichern laufen, wie bei Ruby mit
[ruby-lsp](https://github.com/Shopify/ruby-lsp) (siehe [ADR-007](./007_rubocop.md)).

## Kontext

- Biome übernimmt Linting und Formatierung von JavaScript mit einer einzigen Konfiguration.
- Biome unterstützt kein SCSS. Stylelint mit `stylelint-config-recommended-scss` deckt die
  Sass-Syntax ab, Prettier übernimmt die Formatierung.

## Optionen

- **Biome für JavaScript, Stylelint und Prettier für SCSS (gewählt):** eine Konfiguration pro
  Sprache, Linting und Formatierung getrennt.
- ESLint und Prettier für JavaScript: zwei Tools und zwei Konfigurationen.
- Formatierung von SCSS über Stylelint: aufwendiger zu pflegen als mit Prettier.
- Keine Formatierung von SCSS: Formatierungsunterschiede bleiben in den Diffs.

## Konsequenzen

- Globale Sass-Funktionen wie `darken` bleiben erhalten. Dateien, die sie verwenden, deaktivieren
  `scss/no-global-function-names` am Dateianfang. Eine Umstellung auf `color.adjust` würde alle
  Wagons betreffen.

### References

- https://biomejs.dev/
- https://stylelint.io/
- https://prettier.io/
- https://github.com/stylelint-scss/stylelint-config-recommended-scss
