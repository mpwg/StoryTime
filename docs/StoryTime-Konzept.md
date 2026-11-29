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

## From series title to historical topic

A **series** answers “What order should I listen in?” A **historical topic** answers “What is it about, and when did it happen?” A series can cover several topics. A topic can bring together material from several series and podcasts.

- A **series** contains the podcast, original title, and episodes with their part numbers.
- A **topic** contains a clear name, search aliases, tags, and a parent topic where applicable. Its dating includes a year or range, the precision the evidence supports, and the source. This lets the library distinguish an individual event, a war, and its later reception.
- A **link** connects a topic to a series or episode. It records whether the association comes from titles and descriptions, a transcript, or a manual correction. A related episode appears with the topic and can be played on its own.
- A **reference** connects a person or search phrase to an episode, a text excerpt, and a playback timestamp when available. The app can distinguish central historical figures, people mentioned in passing, and identified guests or speakers.

Automatic historical associations start with titles and descriptions. For the first examples, use a small set of topics maintained from verifiable historical sources. StoryTime may suggest explicitly stated years for other episodes. Articles, episode descriptions, and transcripts can cover different periods. The interface shows whether a date applies to the topic as a whole or to the part covered in an episode. Topics with uncertain dates remain discoverable under **Undated**.

Apple Intelligence is a later, optional way to suggest topics, aliases, and tags. The app can show suggestions alongside supporting excerpts and requires a traceable source before assigning a historical period. Topics without a source stay undated. Series grouping, playback, and manual corrections work independently of model availability.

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

StoryTime uses publisher-provided transcripts where available and offers on-demand local transcription as a later addition. Local transcription can run in the background, can be cancelled even for long episodes, and lets playback continue. People appear in the topic details with the relevant episode and a supporting text excerpt. For the Crimean War, Raglan, Lucan, and Cardigan are examples of people whose roles can be checked against their references. A result with a timestamp starts the episode at that point. A result from plain text shows the excerpt.

## Implementation milestones

| Milestone | Acceptance criteria on the Mac |
|---|---|
| **1. Import and playback** | A public feed imports successfully. The player plays an episode, saves its position, and resumes playback after the app reopens. Refreshing the feed creates no duplicates. |
| **2. Series and history** | StoryTime recognizes the four parts of the public Crimean War series. They play in numerical order and are discoverable through **Krimkrieg**, **Crimean War**, and **Crimea**. The date has a source. Two topics from 1956 remain separate and King Arthur remains undated. |
| **3. Corrections and references** | A correction survives an app restart and a feed refresh. Opening a timestamped transcript reference starts the episode at the corresponding time. Add local transcription and further suggestions for people and topics once the core workflows are verified. |

Pass public podcast feeds to live tests at runtime. Use synthetic feed and transcript fixtures for reproducible edge cases. Keep subscribed URLs and library data in local app storage and out of the repository, test artifacts, and logs.
