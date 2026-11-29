---
name: delegate-coding-efficiently
description: Bei mehrteiliger Programmierung, Fehlersuche, Refactoring oder technischen Tests, wenn abgegrenzte Code-Arbeitspakete für Subagenten infrage kommen. Nicht für einfache Einzeländerungen oder Dokumenterstellung mit bloßem Hilfscode.
---

# Coding effizient delegieren

## Wirtschaftlich entscheiden
Tokens zuerst, bei erfüllter Qualität. Prüfe zuerst direkte Bearbeitung, gezielte Werkzeuge oder deterministische Auswertung. Teile nach eigenständig prüfbaren Ergebnissen, nicht nach möglichst vielen Schritten. Bündle eng gekoppelte Arbeit.

Wäge vor jeder Delegation Startkontext, Recherche, Abstimmung, Prüfung, Integration und Nacharbeit gegen den Nutzen ab. Bei unklarem Nutzen bearbeite das Paket selbst. Ein einzelner Subagent kann umfangreiche Recherche vom Hauptkontext fernhalten; Parallelität allein beweist keine Ersparnis. Fülle keine Agentenplätze aus Prinzip. Trenne Tokenverbrauch, Geldkosten und Laufzeit; erfinde keine Messwerte oder exakten Prognosen.

## Auftrag und Kontext
Starte Subagenten ohne Chatverlauf. In Codex explizit `fork_turns="none"`; andernorts die tatsächliche Werkzeugfunktion prüfen. Fehlt eine isolierte Startmöglichkeit, bearbeite selbst statt stillschweigend alles weiterzugeben. Systemanweisungen und Werkzeugkataloge bestimmt die Umgebung; Kontextisolation ist keine Zugriffssperre.

Ein Auftrag enthält nur:
- Ziel und prüfbares Fertig-Kriterium;
- Zuständigkeit, Grenzen und relevante Nutzer-/Projektvorgaben;
- notwendige Eingaben, genaue Quellen/Fundstellen und bereits gesicherte Fakten mit Stand;
- erwartetes Ergebnis und geeignete Prüfungen.

Gib bekannte relevante Erkenntnisse mit, damit der Agent sie nicht erneut recherchiert. Er darf fehlenden Kontext gezielt nachlesen. Unklare Zuständigkeiten, wichtige Entscheidungen oder Umfangserweiterungen meldet er dem Hauptagenten. Gib ausführenden Agenten nur benötigte Fachregeln, nicht den gesamten Koordinations-Skill.

## Steuerung
Nur der Hauptagent startet weitere Agenten. Jeder Subagent erhält ausdrücklich: „Du bearbeitest dieses Paket und berichtest an den Hauptagenten. Starte keine weiteren Agenten. Du darfst zusätzliche Delegation mit Teilaufgabe und Nutzenbegründung vorschlagen; der Hauptagent entscheidet und beauftragt.“ Eine Zustimmung erlaubt keine eigene Unterdelegation.

Wähle Modell und Denkaufwand aufgabenabhängig aus den aktuell verfügbaren Optionen, soweit die Umgebung dies erlaubt. Berücksichtige Nacharbeit statt nur den niedrigsten Preis. Bei fehlender belastbarer Auswahl nutze das Sitzungsmodell; keine festgeschriebenen Modellnamen oder Konfigurationsänderungen.

Starte unabhängige Pakete parallel, abhängige erst nach ihren benötigten Ergebnissen. Bearbeite währenddessen andere notwendige Arbeit; vermeide häufiges Statusabfragen. Korrekturen gehen zum bestehenden Agenten, unabhängige Aufgaben in einen frischen Kontext. Wiederholte Kontextprobleme sprechen für Zusammenlegung oder Neuzuschnitt. Wiederholt sich derselbe Fehler, ändere gezielt Kontext, Zuschnitt oder Modell oder übernimm selbst; keine unveränderte Wiederholungsschleife.

Bei langen Aufgaben halte Paket, Status, Zuständigkeit, Ergebnisverweis und Abhängigkeiten knapp im bestehenden Arbeitsbereich fest. Prüfe nach Unterbrechungen den tatsächlichen Stand, bevor du Arbeit erneut vergibst. Keine dauerhaften Erinnerungen oder aufwendigen Protokolle allein für Delegation.

## Ergebnis und Abnahme
Rückgabe: Status (fertig, teilweise, Kontext fehlt oder blockiert), Ergebnis/Artefakt, Belege/Prüfungen, Unsicherheiten und Blockaden. Lange Inhalte als zugängliches Artefakt mit kurzer Zusammenfassung und präzisen Fundstellen liefern; Originalbelege bleiben nachlesbar. Keine Denkprotokolle oder starren Kürzungen, die notwendige Belege verlieren.

Der Hauptagent prüft jedes Ergebnis am Fertig-Kriterium. Zusätzliche unabhängige Reviewer nur nach Risiko, Unsicherheit oder ausdrücklicher Vorgabe. Reviewer erhalten Anforderungen, Material und Prüfbelege ohne vorgegebene Schlussfolgerung. Ungeprüftes oder blockiertes bleibt offen. Delegation erweitert weder Auftrag noch Berechtigungen; Nutzerfragen und das Gesamtergebnis bündelt der Hauptagent.

## Coding-Regeln
Schneide Pakete nach Verhalten, Schnittstellen und Änderungszuständigkeiten. Kläre gemeinsam benötigte Schnittstellen vor paralleler Umsetzung. Vermeide gleichzeitige Schreibzugriffe auf dieselben Dateien oder gemeinsam veränderliche Ressourcen; trenne Schreibbereiche oder serialisiere. Ein eigener Agentenkontext isoliert keine Dateien.

Erhalte fremde Änderungen. Verlange passende Tests und prüfe bei der Zusammenführung betroffene Wechselwirkungen. Wiederhole gültige Prüfungen nur bei verändertem Stand oder begründetem Zweifel. Keine pauschalen Worktrees, Commits oder Reviewer pro Paket; Projektvorgaben bleiben verbindlich.

Beispiel: Zwei Fehler in derselben Zustandsmaschine gemeinsam untersuchen. Zwei unabhängige Module können eigene Pakete bilden, wenn Startkontext und Integrationsaufwand den Nutzen nicht aufheben.

## Gemischte Aufgaben
Ordne jedes Paket nach dem gewünschten Ergebnis zu: Codeänderungen folgen `delegate-coding-efficiently`, Recherche und Dokumente `delegate-work-efficiently`. Hilfscode zur Erstellung eines Dokuments ändert dessen Zuordnung nicht. Lade nur die für das jeweilige Paket nötigen Regeln. Beide Skills funktionieren eigenständig.
