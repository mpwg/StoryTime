<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Starter prompt for Codex

Copy the following prompt into a new chat with the cleaned-up StoryTime repository as the working directory.

---

Build **StoryTime**, a new podcast player with a historical timeline. First read `docs/StoryTime-Konzept.md` and check the current state of the repository. Use the cleaned-up repository as your starting point. The first milestone is a **Mac Catalyst app with feed import and playback**, tested on this Mac. Then implement the next milestone from the concept if you can verify it in full. The native iPhone interface comes later.

## Workflow

- Use Apple's Swift and SwiftUI skills. Use `test-driven-development`, `delegate-work-efficiently`, and `delegate-coding-efficiently`. Delegate clearly scoped tasks with separate write scopes when doing so improves the implementation.
- Use **Apple's Xcode MCP** for project creation, destination selection, builds, launches, and tests wherever the relevant tools are available. Check the active connection first. If the Apple server is missing, register it with `codex mcp add xcode -- xcrun mcpbridge`. If Xcode requests approval, identify the specific dialog. If an individual step is technically blocked, use the appropriate local Xcode command-line tool and record how you actually verified the result.
- Create a clean SwiftUI project. Use Xcode 27.2 or later and Apple's JSON project configuration file `project.xcproj` inside the `.xcodeproj` bundle. Configure the iOS app target for **Mac Catalyst** and verify the **My Mac (Mac Catalyst)** destination. Use the Xcode project as the repository's sole project configuration. Use Apple frameworks and assume the current operating system generation.
- Work in small end-to-end increments, starting with a failing test for the desired behavior. Then run the entire affected test suite. Work on `main`, commit verified increments regularly with `Co-authored-by: Codex <codex@openai.com>`, and push to `origin/main`. Check the remote state and working tree before wrapping up.

## First end-to-end increment

Build the app with a SwiftUI library view, a feed URL field, and a list of playable episodes. Use native HTTP and XML handling and use AVFoundation for playback, pausing, seeking, and resuming. Store the library and playback position locally. Keep feed parsing and playback state independent of the interface so Swift tests can cover them without the UI or network. Keep the player alive when switching views.

Verify at least these workflows.

1. Import a public podcast feed on the Mac. Import it again and verify that the matching podcast and episodes merge.
2. Play a real episode and confirm that audio is audible. Verify that the position advances and that seeking works. Restart the app and resume playback.
3. Verify that an invalid feed and a network failure each produce a clear error message and preserve existing episodes and playback positions.

## Next increment after the first Mac test

Add the four-part series *The Charge of the Light Brigade* from the public edition of *The Rest Is History*. Group episodes into series using shared base titles and explicit part numbers. Link the series to the historical timeline and display the sourced date range **Crimean War · 1853–1856**. Test the search terms **Krimkrieg**, **Crimean War**, and **Crimea**. Cover art, bonus episodes, and transcript availability may differ from the club edition. Use synthetic data to test missing bonus episodes and series grouping edge cases. The concept describes the remaining requirements for topic assignment, corrections, and transcript references.

## Feed URLs and test evidence

Keep **real feed URLs out of the repository**, especially private Supporting Cast and Memberful links, including their parameters and tokens. Use public podcast feeds exclusively for live tests and pass their URLs at runtime. Keep raw feeds, private media or transcript URLs, library files, and any other artifacts that grant access out of the repository, commits, and test reports.

In the final report, name the Catalyst build and destination you launched, the workflows you verified, the tests that passed, and any remaining work. Briefly explain significant decisions and link to the relevant files and the pushed revision.

See the [README](../README.md#test-on-mac-catalyst) for Catalyst test instructions.
