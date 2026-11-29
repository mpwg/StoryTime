# Arbeitsregeln für StoryTime

- Nutze bei Swift-Arbeiten die passenden Swift-Skills. Ziehe für SwiftUI insbesondere `swiftui-specialist`, für Liquid Glass `swiftui-liquid-glass`, für neue oder geänderte SwiftUI-APIs in SDK 27 `swiftui-whats-new-27` und für die Modernisierung von Tests `modernize-tests` heran.
- Arbeite nach `test-driven-development`. Schreibe bei Features und Fehlerkorrekturen zuerst einen Test und prüfe, dass er aus dem erwarteten Grund fehlschlägt. Implementiere anschließend das Verhalten, führe die Tests aus und halte sie beim Refactoring grün.
- Nutze XcodeBuildMCP für die Arbeit mit dem Xcode-Projekt, insbesondere für Builds und Tests. Du darfst die jeweils aktuelle Version von Xcode, Swift und den Apple-Zielplattformen voraussetzen.
- Arbeite direkt auf `main`. Committe abgeschlossene Änderungen regelmäßig und pushe sie auf `origin/main`.
- Richte vorerst keine GitHub Actions ein.
