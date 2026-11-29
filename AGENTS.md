# Arbeitsregeln für StoryTime

- Lege zu Beginn jedes Umsetzungsauftrags ein Codex-Goal mit einem überprüfbaren Ziel an. Schließe das Goal erst ab, wenn du den Auftrag vollständig umgesetzt und das Ergebnis geprüft hast.
- Nutze bei jedem Auftrag beide Skills, [delegate-work-efficiently](.agents/skills/delegate-work-efficiently/SKILL.md) und [delegate-coding-efficiently](.agents/skills/delegate-coding-efficiently/SKILL.md). Entscheide anhand ihrer Kriterien, welche Aufgaben du selbst bearbeitest und welche du delegierst.
- Nutze bei Swift-Arbeiten die passenden Skills aus [.agents/skills](.agents/skills/). Ziehe für SwiftUI insbesondere `swiftui-specialist`, für Liquid Glass `swiftui-liquid-glass`, für neue oder geänderte SwiftUI-APIs in SDK 27 `swiftui-whats-new-27` und für die Modernisierung von Tests `modernize-tests` heran.
- Arbeite nach `test-driven-development`. Schreibe bei Features und Fehlerkorrekturen zuerst einen Test und prüfe, dass er aus dem erwarteten Grund fehlschlägt. Implementiere anschließend das Verhalten, führe die Tests aus und halte sie beim Refactoring grün.
- Nutze XcodeBuildMCP für die Arbeit mit dem Xcode-Projekt, insbesondere für Builds und Tests. Du darfst die jeweils aktuelle Version von Xcode, Swift und den Apple-Zielplattformen voraussetzen.
- Arbeite direkt auf `main`. Committe abgeschlossene Änderungen regelmäßig und pushe sie auf `origin/main`.
- Richte vorerst keine GitHub Actions ein.

## Herkunft der Skills

Die SwiftUI-, App-Intents- und Dokument-App-Skills von Apple sowie `app-resizability`, `audit-xcode-security-settings` und `xctrace` stammen aus Xcode 27.2 (Build 27B52). Ihre Vorlagen und Referenzen liegen im Xcode-Bundle unter `Contents/PlugIns/IDEIntelligenceChat.framework/Resources/`. Im Repository heißen die Vorlagen `SKILL.md`, ihre Begleitdateien liegen unter `references/`.

`swiftui-ui-patterns` und `ios-debugger-agent` stammen aus dem lokal installierten Plugin `build-ios-apps` 0.1.2. Die ergänzenden Skills für Liquid Glass, Swift Concurrency, SwiftUI-Refactoring und Performance, Testmodernisierung, TDD und Delegation stammen aus der lokalen Sammlung `~/.agents/skills/`.
