# EV Route Planner – Claude Code/Xcode Bootstrap v3

Planungs- und Orchestrierungsbasis für eine hochwertige native EV-Routenplaner-App für iPhone, iPad und Mac. CarPlay ist eine spätere, entkoppelte Phase.

## Enthaltene Produktbereiche
- lokale und später private iCloud-synchronisierte Routenbibliothek
- Planung auf Mac/iPad, Navigationsstart auf iPhone oder iPad
- versionierte `TripPlan`- und getrennte `ActiveTrip`-Modelle
- robuste Fortsetzung nach Laden, Neustart oder Unterbrechung
- verkehrsabhängige Neubewertung inklusive Energie-, Lade- und Kostenplanung
- Ladeanbieterregeln pro Land
- öffentliche Preise und persönliche Tarifüberschreibungen
- schnellste, günstigste, ausgewogene und stoppärmste Planung
- Essen, Supermarkt, Toilette und weitere POIs als Wegpunkte oder Ladepunktanforderungen
- spätere Apple-Foundation-Models-Integration mit deterministischen Tools
- MCP nur als optionale zukünftige externe Schnittstelle

## Start
1. Xcode-Multiplattformprojekt für iPhone, iPad und Mac anlegen.
2. Paket in das Repository kopieren und committen.
3. Claude Code starten.
4. `/architecture` ausführen.
5. ADRs prüfen; danach `/implement-next-slice`.
6. Nicht triviale Änderungen mit `/codex-review` prüfen.

## Rollen
- Opus: Architektur, ADRs, Zustands-, Sync-, Preis- und Optimierungsmodelle.
- Sonnet: kleine akzeptierte vertikale Slices.
- Codex: unabhängiger Review über das Claude-Code-Plugin.
- Xcode/xcodebuild: maßgebliche Build- und Testumgebung.

## Bauen
`Config/Secrets.template.xcconfig` nach `Config/Secrets.xcconfig` kopieren und den eigenen GoingElectric-API-Schlüssel eintragen; ohne die Datei baut die App nicht.

## Signing
`Config/Signing.template.xcconfig` nach `Config/Signing.xcconfig` kopieren und die eigene Apple-Team-ID eintragen (nur für Builds auf echten Geräten nötig; die Datei wird nicht versioniert).

## Lizenz
AGPL-3.0, siehe [LICENSE](LICENSE). Ladepunktdaten stammen von [GoingElectric](https://www.goingelectric.de) und unterliegen deren Nutzungsbedingungen.
