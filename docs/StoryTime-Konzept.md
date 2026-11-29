# StoryTime

## Produktidee

StoryTime ist ein Podcastplayer für Wissens- und Geschichtspodcasts. Wer eine mehrteilige Geschichte hört, findet ihre Folgen als Reihe in der vorgesehenen Hörreihenfolge. Wer sich für ein historisches Thema interessiert, findet dieselben Folgen über die Zeit, in der die Geschichte spielt. Beide Wege führen direkt zur Wiedergabe.

Die erste Version entsteht für **Mac Catalyst** und wird auf dem Mac getestet. Ein gemeinsames SwiftUI-Projekt bereitet den späteren iPhone-Ausbau vor. Der erste Stand braucht weder einen eigenen Server noch ein Konto.

## Vom Feed zur hörbaren Reihe

1. Die Nutzerin oder der Nutzer fügt eine RSS- oder Atom-Adresse ein. Die Bibliothek zeigt den Podcast und seine Folgen. Der Import übernimmt Titel, Beschreibung, Veröffentlichungsdatum, Medienadresse sowie vorhandene Transkriptverweise.
2. StoryTime erkennt mehrere Teile am gemeinsamen Titelstamm und an ausdrücklichen Teilnummern wie „Part 1“ oder „Teil 1“. Eine Reihe wird ab zwei passenden Teilen angezeigt. Die Wiedergabe folgt den Teilnummern. Dazwischen veröffentlichte Bonusfolgen und identische Veröffentlichungstage ändern daran nichts. Bei einer Lücke bleibt die vorhandene Reihenfolge sichtbar. Ein erneuter Beginn bei Teil 1 kann eine weitere Reihe mit demselben Titelstamm sein.
3. Die Reihenansicht enthält **Reihe abspielen**, **Weiterhören** und die einzelnen Teile. Beim Ende eines Teils startet der nächste verfügbare Teil. Die Position bleibt beim Wechsel auf die Zeitleiste und beim erneuten Öffnen der App erhalten.
4. Beim Aktualisieren des Feeds führt StoryTime Episoden anhand ihrer Identität zusammen. Nutzereingriffe und Hörpositionen bleiben erhalten. Ein Fehler beim Aktualisieren lässt die vorhandene Bibliothek weiter nutzbar.

## Vom Reihentitel zum historischen Thema

Eine **Reihe** beantwortet die Frage „In welcher Reihenfolge höre ich das?“. Ein **historisches Thema** beantwortet „Wovon handelt es und wann ist es passiert?“. Eine Reihe kann mehrere Themen berühren. Ein Thema kann Beiträge aus mehreren Reihen und Podcasts enthalten.

- **Reihe** enthält Podcast, Originaltitel und die Episoden mit ihren Teilnummern.
- **Thema** enthält einen verständlichen Namen, Suchaliasnamen, Tags und gegebenenfalls ein übergeordnetes Thema. Die Datierung enthält ein Jahr oder einen Zeitraum, die belegte Genauigkeit und die Quelle. Die Bibliothek kann dadurch etwa zwischen einem einzelnen Ereignis, einem Krieg und seiner späteren Rezeption unterscheiden.
- **Verknüpfung** verbindet ein Thema mit einer Reihe oder Episode. Sie hält fest, ob die Zuordnung aus Titeln und Beschreibungen, einem Transkript oder einer manuellen Korrektur stammt. Eine Vertiefung erscheint beim Thema und lässt sich einzeln abspielen.
- **Fundstelle** verbindet eine Person oder Suchphrase mit Episode, Textausschnitt und vorhandener Audiozeit. Eine historische Hauptperson, eine beiläufig erwähnte Person und ein identifizierter Gast oder Sprecher können so unterschiedlich angezeigt werden.

Automatische historische Zuordnungen beginnen mit Titeln und Beschreibungen. Für die ersten Beispielfälle eignet sich ein kleiner, aus überprüfbaren historischen Quellen gepflegter Themenbestand. Bei weiteren Folgen darf StoryTime klare Jahresangaben als Vorschlag zeigen. Artikel, Episodenbeschreibungen und Transkripte können unterschiedliche Zeiträume beschreiben. Die Oberfläche macht sichtbar, ob sich eine Angabe auf das Thema insgesamt oder den Ausschnitt in einer Episode bezieht. Ein unsicher datiertes Thema bleibt unter **Ohne Datierung** auffindbar.

Apple Intelligence ist ein späterer, optionaler Weg zu Themen-, Alias- und Tagvorschlägen. Die App kann Vorschläge mit passenden Textbelegen anzeigen und einen historischen Zeitraum erst mit nachvollziehbarer Quelle übernehmen. Fehlt eine Quelle, bleibt die Datierung offen. Reihenbildung, Wiedergabe und manuelle Korrekturen funktionieren unabhängig von der Modellverfügbarkeit.

## So sieht es auf dem Mac aus

Die Seitenleiste zeigt **Podcasts** und **Historische Zeitleiste**. Der mittlere Bereich zeigt die Reihen und Einzelfolgen des gewählten Podcasts oder die chronologische Themenliste. Rechts stehen die Details zur Auswahl. Unten bleibt der Player sichtbar und erlaubt Wiedergabe, Pause und Springen.

In der **Podcastansicht** lassen sich Reihen aufklappen. Ein Klick auf das zugeordnete Thema wechselt zu dessen Detail in der historischen Ansicht. Die **Zeitleiste** zeigt Jahre und Zeiträume in chronologischer Reihenfolge. Zwei Ereignisse desselben Jahres erscheinen als eigene Einträge. Die Suche findet Titel, Aliasnamen und Tags. Veröffentlichungsdaten bleiben in der Episodenliste verfügbar.

Im **Themendetail** stehen der Zeitraum mit Quellen, die Beiträge, die zur Auswahl passenden Tags und **Zum Weiterhören**. Nutzer können eine Folge aus einer Reihe lösen, als Vertiefung zu einem Thema hinzufügen, eine Zuordnung zurücksetzen und eine Datierung korrigieren. Die App merkt sich diese Entscheidungen bei späteren Feedabrufen.

## Referenzfälle

| Stoff | Erwartetes Ergebnis |
|---|---|
| Krimkrieg | Die vier Teile von *The Charge of the Light Brigade* sind eine Hörreihe. Ihr Thema **Krimkrieg · 1853–1856** ist auch unter *Crimean War* oder *Crimea* auffindbar. Tennyson, *The Squire* und die Modefolge erscheinen, soweit im abonnierten Feed vorhanden, als Vertiefungen. |
| Französische Revolution | Die sechs Teile von *The Terror* gehören zur **Terrorherrschaft · 1793–1794** unter der Französischen Revolution. Eine Suche nach der Revolution findet die Reihe. |
| Sueskrise und Ungarnaufstand | Beide Themen stehen eigenständig bei **1956**. Teil 2 von *The Rise and Fall of Hungarian Football* kann zusätzlich zum Ungarnaufstand führen. |
| König Artus | Die vierteilige Reihe behandelt die Artussage. Das Thema bleibt über die Suche und **Ohne Datierung** erreichbar. Eine belegte Datierung kann sich auf eine konkrete Quelle oder Bearbeitung beziehen. |
| Tod von Captain Cook | Die beiden Teile führen zum Ereignis **1779**. Eine allgemeine Cook-Folge kann als Vertiefung zum Thema erscheinen. |

## Transkripte und Personen

StoryTime verwendet vorhandene Transkripte des Herausgebers und bietet anschließend lokale Transkription auf Abruf an. Sie darf auch bei langen Folgen im Hintergrund arbeiten, abbrechbar sein und die Wiedergabe freilassen. Eine Person erscheint im Themendetail mit der Episode und einem Textbeleg. Für den Krimkrieg sind Raglan, Lucan und Cardigan Beispiele für Namen, deren tatsächliche Rolle anhand von Fundstellen geprüft werden kann. Ein Treffer mit Zeitmarke startet die Episode an der Fundstelle. Ein Treffer aus Klartext zeigt seinen Ausschnitt.

## Reihenfolge für den Neustart

| Etappe | Abnahme auf dem Mac |
|---|---|
| **1. Import und Wiedergabe** | Ein öffentlicher Feed lässt sich importieren. Der Player spielt eine Episode, speichert ihre Position und setzt die Wiedergabe nach erneutem Öffnen fort. Ein erneuter Abruf erzeugt keine Dubletten. |
| **2. Reihen und Geschichte** | StoryTime erkennt die vier Teile der öffentlichen Krimkrieg-Reihe. Sie sind in Nummernfolge abspielbar und über **Krimkrieg**, **Crimean War** und **Crimea** erreichbar. Das Datum ist belegt. Zwei Themen von 1956 bleiben getrennt und Artus bleibt undatiert. |
| **3. Korrekturen und Fundstellen** | Eine Korrektur übersteht App-Neustart und Feedaktualisierung. Das Öffnen einer Transkriptfundstelle startet die Episode an der entsprechenden Zeit. Lokale Transkription und weitere Personen- oder Themenvorschläge werden ergänzt, sobald die Grundabläufe geprüft sind. |

Öffentliche Podcastfeeds werden für Live-Tests nur zur Laufzeit übergeben. Für reproduzierbare Randfälle eignen sich synthetische Feed- und Transkript-Fixtures. Abonnierte Adressen und Bibliotheksdaten bleiben im lokalen App-Speicher und tauchen weder im Repository noch in Testartefakten oder Logs auf.
