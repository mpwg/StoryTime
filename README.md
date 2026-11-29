# StoryTime

StoryTime baut aus Podcastfolgen eine Suche und eine Zeitleiste. Die Startseite nimmt eine direkte RSS- oder Atom-URL, Apple-Podcasts-Links und Podcast-Webseiten mit verlinktem Feed entgegen.

## Lokal starten

Voraussetzungen sind Bun ab 1.4.4 und Python 3 mit einer Plattform, die Faster Whisper unterstützt.

1. `bun install`
2. `python3 -m venv .venv`
3. `.venv/bin/python -m pip install -r requirements-transcription.txt`
4. `STORYTIME_WHISPER_PYTHON=.venv/bin/python bun start`

Öffne anschließend [StoryTime](http://127.0.0.1:4310). Als Beispiele eignen sich diese direkten Feeds:

- [The Rest Is History](https://feeds.megaphone.fm/GLT4787413333)
- [Designed in California](https://relay.fm/designed/feed)

Beim ersten Transkribieren lädt Faster Whisper das Standardmodell `base` herunter. Mit `STORYTIME_WHISPER_MODEL` kannst du ein anderes Modell oder einen lokalen Modellordner wählen. Wenn die Folgen ein unterstütztes Transkript anbieten, verwendet StoryTime dieses direkt.

## Verarbeitung und Suche

Der Import übernimmt alle Folgen, die der Feed enthält. Die Hintergrundverarbeitung beginnt mit den neuesten Folgen. Ein erneuter Import aktualisiert die Metadaten und übernimmt neue Folgen. Fehlgeschlagene Folgen können einzeln erneut verarbeitet werden.

StoryTime unterstützt Transkripte in WebVTT, SRT, Podcasting-2.0-JSON, HTML und Klartext. Wenn kein lesbares Transkript verfügbar ist, lädt StoryTime die Audiodatei zur lokalen CPU-Transkription. SQLite speichert die Bibliothek, Verknüpfungen, den Bearbeitungsstand und den Index in `.storytime/library.sqlite`. Mit `STORYTIME_DB` kannst du einen anderen Datenbankpfad festlegen.

Suche und Zeitleiste beginnen beim ausgewählten Podcast. Eine manuelle Verknüpfung gilt zwischen genau zwei Podcasts und in beide Richtungen. Die Zeitleiste lässt sich zwischen erzählter Zeit und Veröffentlichungsdatum umschalten. Fundstellen mit Zeitmarke können im Audioplayer geöffnet werden.

Die Themen-, Personen- und Datumserkennung arbeitet heuristisch mit englischen und deutschen Transkripten. Treffer enthalten den erkannten Ausschnitt zur Kontrolle. Ohne Zeitangabe im gelieferten Transkript bleibt die Fundstelle als Text verfügbar. Umfangreiche Archive und CPU-Transkripte benötigen Zeit.

## Prüfen

- `bun test`
- `bun run check`

[GNU AGPL v3.0](LICENSE)
