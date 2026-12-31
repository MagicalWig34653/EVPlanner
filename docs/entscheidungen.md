# Entscheidungen

## 27.12.2026 · Eigenes Auto (Karte 11A8094C)

- **Kein Musterauto mehr bei Neuinstallation.** Ohne eigenes Auto plant die App nicht, sondern führt zum Anlegen. Grund: Die Planung soll mit dem eigenen Auto rechnen.
- **Ein früher angelegtes Musterauto wird nicht gelöscht.** Es bleibt wählbar und änderbar, weil gespeicherte Routen darauf verweisen.
- **Ein Verbrauchswert statt Kennlinie.** Er gilt bei 90 km/h; Tempo-, Temperatur- und Ladekurve werden aus den Formen des Referenzfahrzeugs skaliert. Grund: Mehr kennt ein Fahrer nicht über sein Auto.
- **Stecker: CCS, Typ 2, CHAdeMO.** NACS fehlt, weil die Stationsquelle dafür keinen Wert liefert.
- **GoingElectric „CCS“ wird ausgewertet** (Schreibweise laut Pluglist des Anbieters am 27.12.2026). Vorher fielen alle CCS-Säulen weg. „Tesla Supercharger CCS“ bleibt außen vor, weil der Zugang nicht für jedes Auto sicher ist.
- **Ladezeit je Stecker.** Es zählt nur ein Anschluss, den das Auto hat, begrenzt durch dessen Leistung für diesen Stecker.
- **Die Auswahl gehört zu den Einstellungen** (`UserPreferences.selectedVehicleID`, optionales Feld, keine Migration nötig).
- **Autos löschen ist nicht Teil dieser Stufe.**
- **Falsche Typen in optionalen Anbieterfeldern gelten als „nicht vorhanden“.** GoingElectric schickt `false` statt eines Textes; daran scheiterte am 27.12.2026 jede Antwort mit solchen Stationen.
- **App-Sprachen Deutsch und Englisch sind im Bundle angemeldet** (`CFBundleLocalizations`). Vorher erschien die App auch auf deutschen Geräten englisch.
- **Das Land einer Station kommt aus den Anbieterdaten** (27.12.2026); nur ohne Angabe wird es per Geocoding bestimmt. Grund: Apple drosselt Geocoding, die Planung scheiterte bei langen Strecken.
- **Die Stoppsuche betrachtet je 10 km nur Stationen, die gewinnen können** (27.12.2026): erste, letzte, schnellste, streckennächste, günstigste, bevorzugte. Grund: mit den echten Stationsdaten dauerte die Planung Minuten.
- **Die Karte startet auf Deutschland statt auf `.automatic`** (27.12.2026): ohne Standortfreigabe jagten sich Kameraausschnitt und Stationsbündelung endlos, die App fror ein.

## 27.12.2026 · Repo veröffentlichbar machen (Karte C885B0FD)

- **Lizenz AGPL-3.0.**
- **Apple-Team-ID steht nur in `Config/Signing.xcconfig`** (nicht versioniert). `Config/Project.xcconfig` bindet sie optional ein, damit Builds ohne die Datei laufen.
- **Mockups mit fremden Markenlogos entfernt.** Die eigenen App-Screenshots (mit Apple-Kartenausschnitt und Apple-Quellenzeichen) bleiben.
- **Test- und Vorschaudaten sind erfunden:** Betreiber „Voltpark“/„Amperia“, Stations-IDs beginnen mit 999. `scripts/check-publishable.sh` (Teil von `verify.sh`) prüft das.
- **Historie bleibt unverändert**; was vor einer Veröffentlichung zu tun ist, entscheidet Lino.

## 27.12.2026 · Nachbesserung eigenes Auto (Karte 11A8094C)

- **Das Auto-Formular fragt vor dem Verwerfen** (Wischen gesperrt, „Abbrechen“ fragt nach), sobald etwas geändert ist. Grund: Eingaben gingen ohne Rückfrage verloren (HIG).
- **Standort- und Kartenstil-Knopf stehen in einer eigenen Spalte unter der Statusleiste**; der Standortknopf kommt nicht mehr aus `mapControls`. Grund: Beide lagen in der Statusleiste und übereinander.

## 27.12.2026 · Beendete Fahrten (Karte 3A2E2E0F)

- **Beenden und Ankommen schließen den Plan ab** (`completed`). Eine beendete Fahrt wird nicht erneut gestartet; dafür gibt es eine neue Planung. Grund: Kartentext.
- **Altbestand wird beim Start der App bereinigt.** Aktive Pläne ohne laufende Fahrt werden abgeschlossen. Laufen mehrere, bleibt die zuletzt angelegte. Grund: sonst bliebe die Fehlermeldung für immer; Fahrten liegen nur auf dem Gerät, Sync ist aus. Vor dem Einschalten von CloudKit neu prüfen.
- **Eine laufende Fahrt blockiert den zweiten Start** mit einem Hinweis.
- **Das Abschließen ändert `updatedAt` nicht**, weil die Liste jede Route nach diesem Datum benennt.

## 27.12.2026 · Bundle-ID (Karte 3A2E2E0F)

- **Eine Bundle-ID `de.linolaske.EVPlanner` für iPhone, iPad und Mac**, registriert über Xcodes automatische Signierung; die Team-ID wird nicht versioniert. Grund: Voraussetzung für den App-Eintrag in App Store Connect.

## 27.12.2026 · Icon und erster TestFlight-Build (Karte 3A2E2E0F)

- Icon: `EVPlanner/AppIcon.icon` (iOS und macOS), Variante A. Vorläufig (Lino: „erstmal A“, eine zweite Meinung steht noch aus).
- Für den Mac-Build nötig und ergänzt: App-Kategorie Navigation, Sandbox-Rechte für ausgehende Netzverbindungen und Standort.
- Exportkonformität: `ITSAppUsesNonExemptEncryption = NO`, die App nutzt nur das HTTPS des Systems.

## 28.12.2026 · Eine Routenberechnung (Karte 23B95F26)

- **Eine Zielwahl ist ein Lauf.** `PlanTripUseCase` holt die Routen einmal und liefert Linien und Ergebnis zusammen; der Vorschau-Weg ist gelöscht. Grund: Vorher zwei Apple-Abrufe, Karte und Plan konnten verschiedene Fahrten zeigen.
- **Eine Alternative ist planbar.** Antippen berechnet Ladestopps und Kosten für die schon geholte Route. Ausgewählt ist sie erst, wenn der Plan steht; scheitert er, bleibt die bisherige Auswahl mit Hinweis. Grund: Vorher änderte die Wahl nur die Karte. Eine Alternative, für die mit dem gewählten Profil kein Ladeplan möglich ist, lässt sich nicht auswählen (Hinweis statt Auswahl).
- **Scheitert die Planung ganz, zeigt die Karte keine Linien.** Grund: Linien ohne Ergebnis stammten aus dem gelöschten zweiten Weg.

## 28.12.2026 · Neues öffentliches Repo (Karte C885B0FD)

- **`MagicalWig34653/EVPlanner` ist neu und öffentlich, mit genau einem Start-Commit** aus dem damaligen Stand von `main` (Linos Zustimmung vom 27.12.2026). Grund: Die alte Historie enthält Team-Kennung, Mac-Pfade und Entwürfe mit fremden Logos.
- **Das bisherige Repo heißt `EVPlanner-history` und bleibt privat.** Ersetzt „Historie bleibt unverändert; … entscheidet Lino“ (27.12.2026). Aus ihm wird nie in das öffentliche Repo gepusht oder gemergt; offene Änderungen werden als Patch übernommen.

## 30.12.2026 · Laufende Fahrt auf iPad und Mac (Karte 3A2E2E0F)

- **Planen bleibt während einer Fahrt möglich; die Fahrt bleibt immer erreichbar.** Die Seitenleiste zeigt dann „Zur laufenden Fahrt“, „Speichern“ führt zur Fahrt zurück, und der Hinweis nach einem abgelehnten zweiten Start ebenso. Grund: Vorher verschwand die Fahrt aus der Ansicht, lief weiter und sperrte jeden neuen Start.
- **Ein abgelehnter Start speichert keine Route.** Grund: Sie blieb sonst ungewollt in „Gespeichert“ zurück.
