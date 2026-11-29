<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# StoryTime

StoryTime is a podcast player for history and other narrative shows. It groups
numbered episodes into listening order and links selected stories to sourced
dates in a searchable historical timeline.

## Run on Mac Catalyst

Open `StoryTime.xcodeproj` in Xcode 27.2 or later. Choose the shared **StoryTime**
scheme and **My Mac (Mac Catalyst)**, then run the app on macOS 27.2 or later.

Choose **Add Feed** and enter an RSS or Atom podcast address. Select an episode
to play it, or open a series to play its parts in order. **Historical Timeline**
lets you search by topic name, alias, tag, or year. Subscriptions, listening
positions, and the active queue are saved locally. With Apple Intelligence
available, StoryTime analyzes episode feed metadata on the device after an
import or refresh. Open the timeline to see progress and supporting excerpts
for the topics, years, and people the analysis finds.
StoryTime passes available show descriptions, author credits, and host
metadata from the feed so the model can identify presenters.

## Test on Mac Catalyst

Use the same scheme and destination. The UI test runner and its test bundle
need an Apple Development signature from the same team. Configure a local
team for the UI test target in Xcode, or pass your local signing settings to
`xcodebuild` for the test run. Approve the macOS **Enable UI Automation**
prompt if it appears.

The default tests cover parsing, import, persistence, historical lookup, series
grouping, playback transitions, and offline input validation. To also run the
live UI test, set `TEST_RUNNER_STORYTIME_PUBLIC_FEED` in the environment running
`xcodebuild`. Run once per public feed, for example **The Rest Is History** and
**Designed in California**. The live test uses a temporary library.
To test historical extraction on a Mac with Apple Intelligence enabled, pass
the two public feeds at runtime as `TEST_RUNNER_STORYTIME_PUBLIC_HISTORY_FEED`
and `TEST_RUNNER_STORYTIME_PUBLIC_DESIGN_FEED`.
Keep all real feed addresses out of the repository.

## License

[GNU Affero General Public License v3.0](LICENSE.md)
