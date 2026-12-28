# UI Vision – EV Planner (iOS 26+)

## Ziel

Der EV Planner soll sich wie eine native Apple-App anfühlen.

Die App soll nicht wie ein klassischer EV-Routenplaner oder ein Dashboard wirken, sondern wie eine moderne Karten-App, die Elektroauto-Navigation nahtlos integriert.

Die Karte ist immer das Zentrum der App.

Der Nutzer soll niemals das Gefühl haben, Formulare auszufüllen.

EV-spezifische Funktionen erscheinen erst dann, wenn sie tatsächlich benötigt werden.

---

# Grundprinzip

Der Standardablauf besteht aus nur vier Schritten:

1. App öffnen
2. Ziel suchen
3. Route ansehen
4. Losfahren

Alles Weitere ist optional.

Die App optimiert automatisch für das gewählte Fahrzeug und dessen Standardpräferenzen.

---

# Kartenansicht

Die Karte nimmt immer den gesamten Bildschirm ein.

Es gibt:

- keine Tab Bar
- keine Dashboard-Ansicht
- keine dauerhaft sichtbare Navigation
- keine Formulare im Startbildschirm

Die Karte bleibt jederzeit sichtbar.

Sie bildet die Grundlage sämtlicher Interaktionen.

---

## Die Karte zeigt

- aktuelle Position
- geplante Route
- Alternativrouten
- alle Ladestationen im sichtbaren Kartenausschnitt
- geplante Ladestopps
- Verkehr
- Sperrungen
- später optional Wetter
- später optional Reichweitenüberlagerung

---

# Suchleiste

Am oberen Bildschirmrand befindet sich lediglich eine Suchleiste.

Sie orientiert sich funktional an Apple Karten.

Der Nutzer kann suchen nach:

- Adressen
- Städten
- Regionen
- POIs
- Restaurants
- Cafés
- Supermärkten
- Toiletten
- Hotels
- Parkplätzen
- Ladestationen
- Ladeanbietern
- gespeicherten Orten
- letzten Zielen

Später zusätzlich natürliche Sprache:

- „Paris“
- „Restaurant entlang der Route“
- „Supermarkt am nächsten Ladestopp“
- „Schnelllader in 80 km“
- „Voltpark in Frankreich“

---

# Profilbutton

Der Profilbutton ist eine eigenständige Aktion neben dem Suchfeld. Auf dem
iPhone liegt er in derselben Kopfzeile des Bottom Sheets; auf iPad mit regulärer
Breite und auf macOS ist er ein Eintrag in der Seitenleiste.

Hier befinden sich sämtliche persönlichen Daten.

Diese Einstellungen gehören bewusst **nicht** auf den Hauptbildschirm.

---

# Profilbereich

## Fahrzeuge

- Fahrzeuge verwalten
- Standardfahrzeug
- Batteriekapazität
- Ladekurve
- Verbrauchsmodell
- aktueller SoC

---

## Ladeeinstellungen

- bevorzugte Anbieter
- ausgeschlossene Anbieter
- Länderregeln
- persönliche Tarife
- Standardtarife

---

## Navigation

- Standardmodus
- Zielreserve
- Mindest-SoC
- Autobahn vermeiden
- Maut vermeiden

„Fähren vermeiden“ wird nicht als wirkungsloser Schalter angeboten: Die
installierte MapKit-Version stellt auf `MKDirections.Request` dafür keine API
bereit.

---

## Orte

- Zuhause
- Arbeit
- Favoriten
- gespeicherte Orte

---

## Gespeicherte Routen

Alle geplanten Routen befinden sich hier.

Eine Route kann:

- gespeichert werden
- umbenannt werden
- dupliziert werden
- archiviert werden
- gelöscht werden
- weiterbearbeitet werden
- auf einem anderen Gerät geöffnet werden
- direkt als Navigation gestartet werden

Später werden gespeicherte Routen über CloudKit synchronisiert.

Die aktive Navigation bleibt davon vollständig getrennt.

---

## Verlauf

- letzte Ziele
- abgeschlossene Fahrten

---

# Startbildschirm

Beim Öffnen sieht der Nutzer ausschließlich:

- Karte
- Suchfeld
- Profilbutton
- Ladestationen im Sichtfeld
- kleines Bottom Sheet

Nicht mehr.

---

# Bottom Sheet

Das Bottom Sheet besitzt mehrere Zustände.

## Zustand 1 – Kompakt

Enthält:

- Suchfeld
- Schnellziele
- letzte Ziele

---

## Zustand 2 – Route gefunden

Es erscheint:

- Start
- Ziel
- Fahrzeit
- Entfernung
- erwartete Ankunft
- Anzahl der Ladestopps
- erwarteter Ziel-SoC
- geschätzte Ladekosten

Primäre Aktion:

**Los**

Sekundäre Aktionen:

- Route speichern
- Route bearbeiten
- Teilen

---

## Zustand 3 – Route bearbeiten

Erst jetzt erscheinen:

- Zwischenstopps
- Ladestopps
- Alternativrouten
- Anbieterregeln
- Tarifregeln
- Fahrzeug
- Servicefilter

Diese Oberfläche wird nur geöffnet, wenn der Nutzer sie benötigt.

---

# Fahrzeug

Das Fahrzeug wird nicht dauerhaft groß dargestellt.

Im Bottom Sheet reicht eine kompakte Zeile:

- Fahrzeugname
- aktueller SoC
- geschätzte Reichweite
- Chevron

Ein Tippen öffnet die Fahrzeugdetails.

---

# Ladestationen

Alle Ladestationen im sichtbaren Kartenausschnitt werden dargestellt.

Nicht nur diejenigen der geplanten Route.

Marker unterscheiden mindestens:

- normale Station
- bevorzugter Anbieter
- geplanter Ladestopp
- eingeschränkter Zugang
- geringe Datenqualität
- unbekannter Status

Farben dürfen niemals die einzige Informationsquelle sein.

Beim Antippen erscheint eine kompakte Informationskarte.

Sie zeigt:

- Betreiber
- Anbieter
- Leistung
- Anschlüsse
- Preis
- persönlichen Tarif
- Entfernung
- Datenalter
- Quelle
- Restaurants
- Toiletten
- Supermärkte
- Hotels

Primäre Aktion:

**Zur Route hinzufügen**

---

# Routenplanung

Eine Route kann jederzeit gespeichert werden.

Auch ohne Navigation.

Gespeichert werden mindestens:

- Start
- Ziel
- Zwischenstopps
- Fahrzeug
- Start-SoC
- Zielreserve
- Optimierungsmodus
- geplante Ladestopps
- Tarifannahmen
- Anbieterregeln
- Servicepräferenzen
- Erstellungsdatum
- Änderungsdatum

Eine gespeicherte Route kann:

- geöffnet
- bearbeitet
- neu berechnet
- direkt gestartet
- archiviert
- geteilt
- gelöscht

werden.

Eine laufende Navigation bleibt immer unabhängig von einer gespeicherten Route.

---

# Navigation

Während der Navigation wird das Bottom Sheet kleiner.

Es zeigt:

- nächstes Manöver
- verbleibende Zeit
- ETA
- Restreichweite
- nächsten Ladestopp
- erwarteten Ankunfts-SoC

Weitere Informationen erscheinen nur bei Bedarf.

---

# Designprinzipien

Die Oberfläche orientiert sich an den aktuellen Apple Human Interface Guidelines für iOS 26.

Grundsätze:

- Karte ist immer Mittelpunkt
- möglichst wenig permanente UI
- Material-/Glass-Effekte
- SwiftUI
- SF Symbols
- Dynamic Type
- VoiceOver
- Reduce Motion
- Dark Mode
- Light Mode
- große Touch-Ziele
- flüssige Systemanimationen
- adaptive Bottom Sheets

---

# UX-Regeln

- Keine Tab Bar.
- Keine Dashboard-Ansicht.
- Keine formularartige Startseite.
- Ziel zuerst, Konfiguration später.
- EV-Funktionen erscheinen kontextabhängig.
- Fahrzeugdaten gehören in den Profilbereich.
- Globale Einstellungen gehören in den Profilbereich.
- Gespeicherte Routen sind jederzeit erreichbar.
- Gespeicherte Routen und aktive Navigation sind getrennte Zustände.
- Alle Ladestationen im aktuellen Sichtfeld werden automatisch geladen und angezeigt.
- Änderungen an einer gespeicherten Route dürfen niemals eine bereits laufende Navigation verändern.
- Die App muss sich jederzeit wie eine hochwertige native Karten-App anfühlen – nicht wie ein klassischer EV-Routenplaner.

---

# Umsetzungsvorgaben für Claude Code

Vor jeder größeren UI-Änderung:

1. Bestehende UI analysieren.
2. Prüfen, ob die Änderung dieser Vision entspricht.
3. Falls nicht, Architektur entsprechend anpassen.
4. Domain- und Routinglogik niemals in SwiftUI verschieben.
5. Wiederverwendbare UI-Komponenten im Design-System aufbauen.
6. Alle neuen Ansichten für iPhone, iPad und später macOS validieren.
7. Accessibility und Dynamic Type testen.
8. Preview-Matrizen und Screenshots dokumentieren.
9. Jede größere UI-Entscheidung in der Dokumentation begründen.
10. Bei Unsicherheit immer die Frage stellen: **„Würde sich diese Oberfläche wie Apple Karten anfühlen?“**

Wenn die Antwort **Nein** lautet, muss das Design überarbeitet werden.

---

## Präzisierung zur Position von Suchleiste und Profilbutton

Die Formulierungen „am oberen Bildschirmrand“ und „Zustand 1 – Kompakt“ sind
räumlich mehrdeutig. Für die Umsetzung liegt das Suchfeld im adaptiven
Browse-Bereich: auf dem iPhone im Bottom Sheet, auf iPad mit regulärer Breite
und auf macOS in der Seitenleiste.

Der Profilbutton gehört ausdrücklich **nie in das Suchfeld**. Auf dem iPhone
steht er als eigenständige 44-Punkt-Aktion direkt neben dem Suchfeld in der
Kopfzeile des Bottom Sheets. Auf iPad mit regulärer Breite und auf macOS
erscheint er unverändert als eigene Zeile in der Seitenleiste. Suche und
persönliche Einstellungen bleiben damit semantisch getrennt, ohne eine weitere
schwebende Steuerung über die Karte zu legen.

Diese Präzisierung ersetzt die frühere, abstraktere Beschreibung einer
gegenüber den Kartensteuerungen schwebenden Ecke. Das neuere und konkretere
iPhone-Zielmockup legt die Hierarchie des kompakten Browse-Zustands eindeutiger
fest: Suchfeld und Profilzugang bilden eine gemeinsame Kopfzeile, darunter
bleiben die Schnellziele bereits im kompakten Zustand sichtbar. Gerade deshalb
gilt weiterhin die Entscheidungsregel: **„Würde sich diese Oberfläche wie Apple
Karten anfühlen?“**
