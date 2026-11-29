<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# StoryTime

## Product concept

StoryTime is a player for educational and history podcasts. Listeners following a multipart story can find its episodes together in the intended listening order. Listeners exploring a historical topic can find those same episodes by the period the story covers. Both routes lead directly to playback.

The first version targets **Mac Catalyst** and is tested on the Mac. A shared SwiftUI project lays the groundwork for a future iPhone interface. The first version works without a dedicated server or an account.

## From feed to playable series

1. The listener enters an RSS or Atom URL. The library shows the podcast and its episodes. The import captures titles, descriptions, publication dates, media URLs, and any transcript links.
2. StoryTime recognizes multipart series through shared base titles and explicit part numbers such as “Part 1” or “Teil 1”. A series appears when at least two parts match. Playback follows the part numbers, including when bonus episodes appear between parts or several parts share a publication date. If a part is missing, the available parts stay in order. Numbering that restarts at part 1 can indicate a separate series with the same base title.
3. The series view contains **Play Series**, **Continue Listening**, and the individual parts. When one part ends, the next available part starts. The playback position survives switching to the timeline and reopening the app.
4. When a feed refreshes, StoryTime merges episodes by identity. User changes and playback positions persist. The existing library remains usable if refreshing fails.

## From feed to historical topic

A **series** answers “What order should I listen in?” A **historical topic** answers “What is it about, and when did it happen?” A series can cover several topics. A topic can bring together material from several series and podcasts.

- A **series** contains the podcast, original title, and episodes with their part numbers.
- A **topic** contains a clear name, search aliases, tags, and a parent topic where applicable. Its dating includes a year or range, the precision the evidence supports, and the source. This lets the library distinguish an individual event, a war, and its later reception.
- A **link** connects a topic to a series or episode. It records whether the association comes from titles and descriptions, a transcript, or a manual correction. A related episode appears with the topic and can be played on its own.
- A **reference** connects a person or search phrase to an episode, a text excerpt, and a playback timestamp when available. The app can distinguish central historical figures, people mentioned in passing, and identified guests or speakers.

StoryTime analyzes the episode title and description together with podcast and publication context. Declared host roles, author credits, and the show's description help the on-device Apple Intelligence model distinguish presenters from historical participants. The model identifies substantial topics, important people, and historical years explicitly stated in the feed. These findings include a supporting excerpt. A small catalog of sourced topics provides canonical names, aliases, and external dates. The interface distinguishes the period covered by an episode from the externally sourced date of a topic. Topics without an external date remain discoverable under **Undated**.

Other parts of a multipart series supply context where available. Each displayed excerpt comes from the episode it accompanies. StoryTime attaches a catalog date only when the feed context supports a compatible historical year. Otherwise the finding keeps its feed evidence and stays undated. Analysis starts after importing or refreshing a feed and reuses saved findings for unchanged episodes. The listener can pause and resume the analysis from the timeline. Series grouping and playback work independently of model availability.

## Mac interface

The sidebar shows **Podcasts** and **Historical Timeline**. The center pane shows the selected podcast's series and standalone episodes or the chronological topic list. The right pane shows the selected item's details. The player stays visible at the bottom and supports playback, pausing, and seeking.

In the **podcast view**, listeners can expand series. Clicking a linked topic opens its details in the historical view. The **timeline** shows years and date ranges in chronological order. Two events in the same year appear as separate entries. Search matches titles, aliases, and tags. Publication dates remain visible in the episode list.

The **topic details** show the date range with sources, the relevant entries and tags, and **Further Listening**. Listeners can detach an episode from a series, add an episode to a topic as related listening, reset an association, and correct a historical date. The app preserves these choices when feeds refresh.

## Reference cases

| Subject | Expected result |
|---|---|
| Crimean War | The four parts of *The Charge of the Light Brigade* form one series. Searches for **Krimkrieg**, **Crimean War**, and **Crimea** find the topic **Crimean War · 1853–1856**. The episodes on Tennyson, *The Squire*, and fashion appear under Further Listening when available in the subscribed feed. |
| French Revolution | The six parts of *The Terror* belong to **Reign of Terror · 1793–1794**, under the French Revolution. Searching for the Revolution finds the series. |
| Suez Crisis and Hungarian Revolution | Both topics appear as separate entries in **1956**. Part 2 of *The Rise and Fall of Hungarian Football* can also link to the Hungarian Revolution. |
| King Arthur | The four-part series covers Arthurian legend. The topic remains accessible through search and **Undated**. A sourced date may apply to a specific source or adaptation. |
| Death of Captain Cook | Both parts link to the **1779** event. A general episode on Cook can appear under Further Listening for the topic. |

## Transcripts and people

People appear in the topic details with the relevant episode and a supporting excerpt from the feed. Raglan, Lucan, and Cardigan are examples from the Crimean War. A future increment can use publisher transcripts or local transcription to provide more detailed evidence and jump to a timestamp when one is available.

## Implementation milestones

| Milestone | Acceptance criteria on the Mac |
|---|---|
| **1. Import and playback** | A public feed imports successfully. The player plays an episode, saves its position, and resumes playback after the app reopens. Refreshing the feed creates no duplicates. |
| **2. Series and history** | StoryTime recognizes the four parts of the public Crimean War series. They play in numerical order and are discoverable through **Krimkrieg**, **Crimean War**, and **Crimea**. The date has a source. Two topics from 1956 remain separate and King Arthur remains undated. |
| **3. Corrections and references** | A correction survives an app restart and a feed refresh. Opening a timestamped transcript reference starts the episode at the corresponding time. Add local transcription and further suggestions for people and topics once the core workflows are verified. |

Pass public podcast feeds to live tests at runtime. Use synthetic feed and transcript fixtures for reproducible edge cases. Keep subscribed URLs and library data in local app storage and out of the repository, test artifacts, and logs.
