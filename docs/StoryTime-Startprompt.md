# Startprompt für Codex

Kopiere den folgenden Prompt in einen neuen Chat mit dem bereinigten StoryTime-Repository als Arbeitsverzeichnis.

---

Setze **StoryTime** als neuen Podcastplayer mit historischer Zeitleiste um. Lies zuerst `docs/StoryTime-Konzept.md` und prüfe den aktuellen Zustand des Repositories. Arbeite vom bereinigten Stand aus. Die erste Lieferetappe ist eine auf diesem Mac getestete **Mac-Catalyst-App mit Feedimport und Wiedergabe**. Führe danach die nächste Etappe aus dem Konzept aus, solange du sie vollständig prüfen kannst. Die native iPhone-Oberfläche kommt später.

## Arbeitsweise

- Nutze Apples bereitgestellte Swift- und SwiftUI-Skills. Nutze `test-driven-development`, `delegate-work-efficiently` und `delegate-coding-efficiently`. Delegiere klar abgegrenzte Pakete mit getrennten Schreibbereichen, wenn das die Umsetzung verbessert.
- Verwende **Apples Xcode-MCP** für Projektanlage, Zielauswahl, Build, Start und Tests, soweit die jeweiligen Werkzeuge verfügbar sind. Prüfe zuerst die aktive Verbindung. Der Apple-Server lässt sich bei fehlender Registrierung mit `codex mcp add xcode -- xcrun mcpbridge` einrichten. Falls Xcode die Freigabe verlangt, benenne den konkreten Dialog. Nutze für einen technisch blockierten Einzelschritt die passende lokale Xcode-CLI und dokumentiere den tatsächlich verwendeten Prüfweg.
- Lege ein sauberes SwiftUI-Projekt an. Verwende Xcode 27.2 oder neuer und Apples JSON-Projektkonfiguration `project.xcproj` im `.xcodeproj`-Paket. Richte das iOS-App-Target für **Mac Catalyst** ein und prüfe das Ziel **My Mac (Mac Catalyst)**. Halte das Xcode-Projekt als einzige Projektkonfiguration im Repo. Verwende Apples Frameworks und setze die aktuelle Betriebssystemgeneration voraus.
- Entwickle in kleinen, durchgängigen Schritten mit einem zunächst fehlschlagenden Verhaltenstest. Verifiziere anschließend die gesamte betroffene Testsuite. Arbeite auf `main`, committe geprüfte Schritte regelmäßig mit `Co-authored-by: Codex <codex@openai.com>` und pushe auf `origin/main`. Prüfe vor Abschluss Remote-Stand und Arbeitsbaum.

## Erster durchgängiger Schritt

Erzeuge die App mit einer SwiftUI-Bibliothek, Eingabe für eine Feed-Adresse und einer Liste abspielbarer Folgen. Verwende eine native HTTP- und XML-Verarbeitung sowie AVFoundation für Wiedergabe, Pause, Springen und Wiedereinstieg. Speichere Bibliothek und Hörposition lokal. Trenne Feedparser und Hörzustand so von der Oberfläche, dass Swift-Tests sie ohne UI oder Netzwerk prüfen können. Halte den Player beim Wechsel zwischen Ansichten am Leben.

Prüfe mindestens diese Abläufe:

1. Ein öffentlicher Podcastfeed lässt sich auf dem Mac importieren. Ein erneuter Import führt denselben Podcast und dieselben Episoden zusammen.
2. Eine echte Episode spielt hörbar. Die Position bewegt sich und lässt sich ändern. Nach App-Neustart kann die Wiedergabe fortgesetzt werden.
3. Ein ungültiger Feed und ein Netzwerkfehler liefern eine verständliche Meldung. Vorhandene Folgen und Hörpositionen bleiben erhalten.

## Nächster Schritt nach dem ersten Mac-Test

Ergänze die vierteilige Reihe *The Charge of the Light Brigade* in der öffentlichen Ausgabe von *The Rest Is History*. Bilde Reihen anhand gemeinsamer Titelstämme und ausdrücklicher Teilnummern. Verknüpfe sie mit der historischen Zeitleiste und zeige den belegten Zeitraum **Krimkrieg · 1853–1856**. Prüfe die Suchbegriffe **Krimkrieg**, **Crimean War** und **Crimea**. Cover, Bonusfolgen und Transkriptverfügbarkeit können von der Club-Ausgabe abweichen. Prüfe fehlende Bonusfälle und Reihenrandfälle mit synthetischen Daten. Weitere Anforderungen an Zuordnung, Korrekturen und Fundstellen stehen im Konzept.

## Feed-Adressen und Testnachweis

Speichere **keine echten Feed-Adressen im Repository**. Das gilt besonders für private Supporting-Cast- und Memberful-Links sowie deren Parameter und Tokens. Greife für Live-Tests ausschließlich auf öffentliche Podcastfeeds zu. Übergib deren Adressen nur zur Laufzeit. Hänge keine Rohfeeds, privaten Medien- oder Transkript-URLs, Bibliotheksdateien oder sonstige zugangstragende Artefakte an das Repo, an Commits oder an Testberichte.

Melde am Ende, welchen Catalyst-Build du auf welchem Ziel gestartet hast, welche Abläufe du tatsächlich geprüft hast, welche Tests bestanden haben und welche Punkte noch offen sind. Erläutere wesentliche Entscheidungen knapp und verlinke die relevanten Dateien und den gepushten Stand.
