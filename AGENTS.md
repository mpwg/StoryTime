<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# StoryTime project guidelines

- Use English for the app UI and all GitHub-facing material, including source code comments, repository documentation, commit messages, issues, and pull requests.
- Add an `SPDX-License-Identifier: AGPL-3.0-only` header to each first-party file in the format's comment syntax. For formats without comments, use file metadata.
- Start each implementation task by creating a Codex Goal with a verifiable objective. Complete the goal only after implementing the full request and verifying the result.
- Use both [delegate-work-efficiently](.agents/skills/delegate-work-efficiently/SKILL.md) and [delegate-coding-efficiently](.agents/skills/delegate-coding-efficiently/SKILL.md) for every task. Follow their criteria to decide what to handle directly and what to delegate.
- Check whether a suitable package or native component already exists before implementing functionality yourself. Decide whether to use it based on its fit for the project.
- Use the relevant [.agents/skills](.agents/skills/) for Swift work. Consult `swiftui-specialist` for SwiftUI, `swiftui-liquid-glass` for Liquid Glass, `swiftui-whats-new-27` for new or changed SwiftUI APIs in SDK 27, and `modernize-tests` when modernizing tests.
- Follow `test-driven-development`. For features and bug fixes, write a test first and confirm that it fails for the expected reason. Then implement the behavior, run the tests, and keep them passing during refactoring.
- Prefer automated tests to Computer Use whenever possible. Use Xcode UI tests for end-to-end app interactions.
- Never commit or store private feed URLs, their query parameters or access tokens anywhere in this repository. Use established public podcast feeds for live tests, especially *The Rest Is History* and *Designed in California*. Supply their URLs only at runtime, as required by the [start prompt](docs/StoryTime-Startprompt.md).
- Use XcodeBuildMCP when working with the Xcode project, especially for builds and tests. You may assume current versions of Xcode, Swift, and the Apple target platforms.
- Work directly on `main`. Commit completed changes regularly and push them to `origin/main`.
- Report results accurately. State what you verified and disclose any failures, limitations, or remaining work.
- Include `Co-authored-by: Codex <codex@openai.com>` in every commit Codex creates.
- Defer setting up GitHub Actions.

## Skill sources

Apple's SwiftUI, App Intents, and document app skills, along with `app-resizability`, `audit-xcode-security-settings`, and `xctrace`, come from Xcode 27.2 (build 27B52). Their templates and references are in the Xcode bundle under `Contents/PlugIns/IDEIntelligenceChat.framework/Resources/`. In this repository, each template is named `SKILL.md` and its supporting files live under `references/`.

`swiftui-ui-patterns` and `ios-debugger-agent` come from the locally installed `build-ios-apps` plugin, version 0.1.2. The supplementary skills for Liquid Glass, Swift Concurrency, SwiftUI refactoring and performance, test modernization, TDD, and delegation come from the local `~/.agents/skills/` collection.
