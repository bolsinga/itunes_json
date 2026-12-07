# RFC 0005: A Derived Archive Database

Status: Accepted (approved 2026-11-27) and implemented. `archive` is the derived archive. `patch`, `repair`, `batch`, `query` and the database outputs of `backup` are removed. What is left is wiring the daily update into `backup` (see "Open questions").

## Summary

Build the normalized archive database from the existing git history with code, and without rewriting the history. Today's `itunes.json` is the most accurate source for everything about a song except its play count, play date and add date, so the database takes those fields from the newest data. It takes the play history from a fold over the snapshots, oldest first, with fixed rules for the cases where the history is wrong. Each step of the fold adds one snapshot, so the one-time build from history and the daily update are the same code. The data problems that blocked the old `archive` are findings that the tool reports, and not errors that stop it.

This replaced the `archive` SQL (RFC 0003, which is rewritten to describe what is left) and made `patch` and `repair` (RFC 0002, kept for the record) unnecessary for building the database, so they were removed. Its schema replaced the one of RFC 0004, which is also kept for the record. The sections below are written as the design was approved. "Motivation" describes the old `archive`, and "Plan for each Data issue" and "Verification" say what happened to each issue and check.

## Motivation

The old `archive` did not finish on the full history, even with every lax flag. Each blocker was a piece of old data that the old design needed to be fixed first:

- **[#921](https://github.com/bolsinga/itunes_json/issues/921):** an artist's sort name is set on some tracks before others. The rename in `updateArtists` lands on a row that already exists and the `artistids` insert fails.
- **[#924](https://github.com/bolsinga/itunes_json/issues/924):** five persistent IDs appear twice in 939 snapshots, up to 2025-02-07.
- **[#929](https://github.com/bolsinga/itunes_json/issues/929):** 271 play dates are shared by different tracks, so `UNIQUE(date)` fails.
- **[#935](https://github.com/bolsinga/itunes_json/issues/935), [#936](https://github.com/bolsinga/itunes_json/issues/936):** tracks with year 0 (from 2014) and with no track count (from 2026) fail the strict checks. Every snapshot that has one fails to build.

The existing answer is to repair the data (RFC 0002): rewrite every tag onto a new branch. That has costs:

- It rewrites the git tags and commits, which RFC 0001 calls an on-disk contract.
- Each problem needs its own repair type, and some have none (no track count repair exists).
- It fixes old snapshots so that a per-snapshot schema check passes, when the database does not need old snapshots to describe the song.

Most of these problems are in fields that today's data already has right. They only block the database because `archive` reads the attributes from every snapshot. If the attributes come from the newest data, most of the blockers go away without touching the history.

The old `archive` SQL was also long, had no unit tests, kept every flat snapshot database in memory at once, and had no incremental path.

## Principles

1. **The repository is the source. The database is derived from it.** The database is never edited and is always rebuildable from the history and the rules. A rule that turns out wrong is fixed in code, and the database is rebuilt.
2. **The history is never rewritten.** No tag or commit changes.
3. **The newest data wins for what Music can edit.** Names, sort names, track and disc numbers and counts, year and duration come from the newest snapshot that has the track.
4. **The history wins for what Music cannot edit or reset.** Play counts, play dates and the date added come from the history.
5. **A bad value is reported, never made up.** The code does not invent a year, a count or a date. It records a finding, so the author can fix the data in Music, and the database is rebuilt.
6. **One code path for a rebuild and for an update.** Both run the same step over one snapshot.
7. **No timing fidelity is lost.** A date is stored exactly as the snapshot recorded it. The archive never rounds, shifts or reformats one. See "Date fidelity".

## Detailed design

### Two layers

| Layer | Tables | How it is written |
|---|---|---|
| **Catalog** | `artists`, `albums`, `songs` | Each run sets every track in the snapshot to its newest attributes, including its genre, so Music is the source of truth for it (an empty genre in the newest snapshot is an empty genre). A track that is not in the snapshot keeps the row it has. |
| **Timeline** | `added`, `released`, `plays`, `playstate`, `findings` | Folded over the snapshots, oldest first. Append-only. |

Because the catalog is set from the newest data and not from a replay, there are no renames to track. A renamed artist or album is just a different name on the same song. The `artistids` and `albumids` mapping tables, and all of `updateArtists` and `updateAlbums`, are not needed. After a run, an artist that no song or album refers to is deleted, and an album that no song refers to is deleted. Each is logged before it is deleted: an `artistRemoved` or `albumRemoved` finding in the same transaction holds the whole row (for an artist its name and sort name, for an album its owner, name, sort name, counts and compilation flag), and it is also written to the log. This is decided.

### Catalog rules

- **Newest valid value.** For each attribute, the value comes from the newest snapshot in which the track has a valid one. For a track that is in the newest snapshot, this is almost always that snapshot. The fallback only matters for a value that is invalid in the newest snapshot and was valid before. Old snapshots are never checked against the schema, so a year 0 in 2015 does not matter if the newest data has a year.
- **Sort names.** An artist's sort name is the sort name that any of its tracks in the snapshot has. This is what `updateArtists` does today with a sibling row, applied to one snapshot, and it removes the rename that fails in #921. Two cases are logged, so they can be found and counted:
  - **`sortNameFilled`:** some tracks of an artist have a sort name and others have none (#941). The sort name is filled in for all of them, and the finding holds the artist, the sort name used, and how many tracks had it and how many did not. This is decided. It is a report to learn from: if the cases turn out to be harmless, the report can be removed, and if they are worth fixing, the finding lists them.
  - **`sortNameConflict`:** two different non-empty sort names are found. The one used is the most common, then the first alphabetically.
- **Duplicate persistent IDs ([#924](https://github.com/bolsinga/itunes_json/issues/924)).** A snapshot can have two different library entries with one ID. Before anything else reads it, the snapshot is reduced to one entry per ID. The entry kept is the one with the earliest `dateAdded`, then the smallest `size`, because the original file is the most likely to be in the next snapshot too. A stable choice matters more than a recent one, because the play fold below compares each snapshot with the one before it. The dropped entry gives a `duplicatePersistentID` finding. No snapshot after 2025-02-07 has one, so the newest data is not affected.
- **Album owner (decided).** Today an album belongs to the track's artist (`artist ?? albumArtist`), so a compilation whose tracks have different artists becomes one album for each of them. The owner of an album is now, in this order:
  1. the track's `albumArtist`, if it is not empty, with its `sortAlbumArtist` as the sort name;
  2. otherwise, if the track has the compilation flag, the artist named `Various Artists`, unless one artist has all the songs of the album (below);
  3. otherwise the track's artist, as today.

  The `Various Artists` row is an ordinary `artists` row. A compilation that has `Various Artists` as its Album Artist in Music and one that gets it from rule 2 are the same row. A compilation by several artists has no Album Artist, and that is normal, so it is not a finding. This is the only stand-in name in the design, and it is fixed and visible. A song keeps its own track artist in `songs.artistid`. Only `albums.artistid` is the owner.

  **One artist on a flagged album (decided).** Music flags any collection, such as a greatest hits or a box set, and not only compilations of several artists. Rule 2 is about an album and not about a track, so the tracks of a snapshot are looked at together. The tracks that have the flag and no Album Artist are grouped by album name, disc number, disc count and track count, as an album row is. A group that has one artist on all its songs, and at least as many songs as its track count, is owned by that artist (rule 3). A group that has several artists, or fewer songs than its track count, is owned by `Various Artists`, since the artists of the songs that are not in the library are not known (one song of a tribute album is still a compilation). The decision is made for each disc and each snapshot, and the group is worked out once for a snapshot. In the first full run, 5 albums of one box set change owner and nothing else does.
- **Album identity (decided).** An album is `(owner, name, trackcount, disccount, discnumber, compilation)`, as in RFC 0004 with the owner changed. Disc number stays in the identity, so each disc of a multi-disc album is its own album row, and the discs of one compilation are separate rows under one owner. Tracks of one disc that disagree on a count or on the compilation flag are still split, and so are the tracks of a compilation where only some have an Album Artist. It is decided to log each such case as an `albumSplit` finding and leave the identity as it is. The listening history (RFC 0008) joins the discs of one album into one album, by the owner, the name, the disc count and the compilation flag, and the track count for an album of one disc; the archive keeps its row for each disc. The first full run shows how often it happens, and the findings show how to fix it.
  - **Compilation flag and owner.** `compilationFlagMismatch` is written for an album row where `Various Artists` owns it and it has no compilation flag (`variousArtistsNotCompilation`). A flag on an album of one artist is not a finding, since it is how Music marks a collection, and "Album owner" gives such an album to its artist. It only logs, like `albumSplit`, since Music is where the flag or the owner is fixed.
  - **Disc names.** `discNameMismatch` is written for an album that has more than one name because the name of a disc ends in its disc number, such as "The Beatles (White Album) [Disc 1]" and "The Beatles (White Album) [Disc 2]". Each disc is its own album row already, so the name does not have to say which disc it is, and Music does not group discs that have different names. The names are compared for one owner after a marker at their end is taken off: "[Disc 1]" or "(CD 2)" in brackets or parentheses, or "- Disc 2", ": Disc Two" and ", Disc 2", with "disc", "disk" or "cd" and a number in digits or as a word from one to six, and an "of N" or "/N" after it. It is written when two or more names have the same name left and at least one had a marker. A name that is the same for every disc is not a finding, and neither is a marker that is on one name only. The detail has the shared name, the owner, and each name with its disc numbers, disc counts and number of tracks. It only logs, like `albumSplit`, since the names are fixed in Music, and a finding is not written again while the previous snapshot had it. There is no schema change: the `findings` table is the log.
  - **Title variants.** `albumTitleVariant` is written for the albums of one owner that have more than one name with the same title once the suffixes at the end are taken off: any number of "(...)", "[...]" and " - ..." (a dash with a space on each side, so "Jay-Z" has none). The titles are compared in lowercase. "Fade" and "Fade (Bonus)", "The Whole Love" and "The Whole Love (Bonus Disc)", "Grand Bargain!" and "Grand Bargain! - Single", and "Very Best Of Buck Owens (Vol. 1)" and "(Vol. 2)" are found, which `discNameMismatch` cannot, since it knows only disc markers. Some are meant, such as a remaster next to the original, and some are a disc that has a name of its own, and the finding does not tell them apart. Albums that only differ by their disc markers are `discNameMismatch` and are not found again here. A name that is the same for every disc, a suffix on the only name, and albums of different owners are not findings. The detail has the title, the owner, and each name with its disc numbers, disc counts and number of tracks. It only logs, and it follows the same rules as the other album findings.
  - **Same track number.** `duplicateTrackNumber` is written for an album row (so for one disc) and a track number that songs with different names have, with the songs and their IDs. One of them has the wrong number, which is for Music to fix. Songs with the same name are the same track under more than one ID, which is not this. The first full run has 3: BEST TROUBADOR, the Pixies "Fine Line Music Café" and The Fall's "Totally Wired".

  - **When it is written.** Tracks are grouped by album name and disc number. A group is a split when it would become more than one album row for one of two reasons. Either the tracks have the same owner and differ in track count, disc count or compilation flag, or at least one track has the compilation flag and the tracks differ in owner. Albums with the same name by different artists are not a split, because neither has the compilation flag.
  - **What it holds.** The album name and disc number, the reason, each variant (the owner, track count, disc count and compilation flag) with how many tracks have it, and the persistent IDs of the tracks that are not in the most common variant. These are the tracks to look at in Music, and they show whether taking the most common value would be right.
- **Only music.** The archive has the tracks that `Track.isMusic` accepts, as the old flat databases did. Podcasts, voice memos, TV shows, videos, books, apps and a track with no artist are left out of the catalog and the timeline, without a finding.
- **Tracks that are no longer in the library.** Their rows stay, with the attributes of the last snapshot that had them. Their plays are part of the listening history. This is decided. `songsgone` has a row for each song that is not in the newest snapshot, with the tag of the newest snapshot that had it (`lastseen`), and the `removedsongs` view lists those songs. The `songlastseen` view gives the tag of the newest snapshot that has each song, for a song that is not gone too.
- **Invalid tracks.** A track that lacks a required number (RFC 0004, "Missing values") in every snapshot that has it gets a finding (`invalidTrack`, naming what is missing). The track is left out of the catalog and the timeline. This is the 132 tracks with year 0 and the 17 with no track count in the newest snapshot. It is a data problem to fix in Music. This is decided: the track is excluded, not given an unknown value, and when it is fixed its whole history is folded, with no rebuild. See "Invalid tracks" for how.

- **Play before the date added (decided, [#989](https://github.com/bolsinga/itunes_json/issues/989)).** A play that is dated more than a day before the song's date added is a sign that the date added was reset (a file added again, or a bulk import), or that the plays came from another ID of the same track. `playBeforeAdded` is written once for a song, for the first such play, with the play date and the date added. A play that is carried to a successor counts too. The date added stays the first one that was seen, and the `added` table is not changed. The `playsbeforeadded` view lists the songs with the first play, the date added and the days between, so they can be listed without reading the findings. The first full run has 7: 5 White Denim songs from the 2009-02-09 import, Spent "Unwrapped, Ungiven" (carried from the old ID) and Alan Jackson "It's Five O'Clock Somewhere".
- **A track that is more than one song (decided, [#983](https://github.com/bolsinga/itunes_json/issues/983)).** The same recording can be in the library under more than one persistent ID, one after the other (an ID that changed) or at the same time (an import done twice). Songs are the same track when they have the same artist, album, disc number, name and track number, with names compared as Swift compares strings, so a decomposed and a precomposed accent are the same. When a track has exactly one song in the library and others that are not, each of the others gets a row in `successors`: the song, the song in the library, the tag, and `carried`. The song's plays are added to the successor's total as one row of `plays`, dated as the song's last play and with `carried` as its delta, so the successor's total starts from the song's. The exception is a copy, where the date of the song's last play is also a play date of the successor, as for "Gholü" by Oh Sees, whose removed copy had the first 20 plays of the current one. A copy carries nothing, and `carried` is 0. A song that was carried into is carried on when it is replaced in turn, so the last song in a chain has the whole total. A track that has more than one song in the library is left alone, since none is the newest. It is reported by `backup --report` and is for Music to fix, and the songs are linked when only one is left. The rows of the old song stay, as history. The `tracks` view leaves out a song that has a successor, so a track is there once with its whole total, and `finalsuccessors` gives the song at the end of each chain.

### The play fold

For each song, the state is `seencount` and `seendate`: the last count and date that the fold accepted as a baseline. The cumulative play count is the `count` of the song's last row in `plays`. A snapshot gives each song an observation `(c, d)`: the `playCount` (a missing count is 0) and the `playDateUTC` (maybe empty). `c` is Music's own count, and it is what is compared and what the baseline becomes. A count of 0 with a date is read as one play, as `Play.normalize` does today, only where a play is added: a first sighting (case 1) and a reset (case 6). It is never kept as the baseline. Music has dropped the count of 497 songs to 0 and kept the date, and if the baseline became 1, the next real play (a count of 1 with a later date) would look like no change in the count and would not be added.

The rule from the author's notes is that a play count only increases, and when it increases the play date moves forward, and a play date never moves back. Music does not always keep to it, because it sometimes loses a date or resets a count to zero. These are the cases, checked in order. "Forward" means `d` is later than `seendate` by more than the DST quirk. An empty `seendate` is earlier than any date. The quirk is a difference of 1, 2, 3 or 4 whole hours, either way. Dates are whole seconds, so the difference is exact. A difference of 0 is the same date. The bound is from the history: the author's library has play dates that moved by 1 to 3 hours and dates added that moved by 1 to 4 hours, in a few snapshots that moved most songs at once (a daylight saving change, and one snapshot with another shift on top of it). A bound keeps an unrelated pair of dates, which is a whole number of hours apart about 1 time in 3600, from being read as the same date. This is the rule of `Date.compareQuirk`, which is changed to it. The whole-hour rule of any size and the 12 hour bound in the archive SQL go away.

| # | Observation compared with the state | What the fold does | Finding |
|---|---|---|---|
| 1 | The song has no state yet, `c > 0`, `d` present | Add a play of `c` at `d`. Set the state to `(c, d)`. | none |
| 2 | No state yet, `c > 0`, `d` empty | No play. Set the state to `(0, '')`, so these plays are counted when a date appears. | `noPlayDate` |
| 3 | `c == seencount`, `d` empty or equal up to the quirk | Nothing. | none |
| 4 | `c > seencount`, `d` forward | Add a play of `c - seencount` at `d`. Advance the state to `(c, d)`. | none |
| 5 | `c > seencount`, `d` empty or not forward | No play. The state does not change, so the next good observation counts these plays. | `countUpDateNotForward` |
| 6 | `c < seencount`, `d` forward | The count was reset and the song was played. Add a play of `max(c, 1)` at `d`. Set the state to `(c, d)`. | `countReset` |
| 7 | `c < seencount`, `d` empty or not forward | No play. Set the state to `(c, seendate)`, so later plays count from the lower number. | `countDecreased` |
| 8 | `c == seencount`, `d` forward | No play. Move `seendate` to `d`. | `dateForwardNoCount` |
| 9 | `c == seencount`, `d` back by more than the quirk | Nothing. | `dateBackward` |

A song with no state, a count of 0 and no date has never been played, and gets no state. `seendate` is empty only while `seencount` is 0.

Cases 4 and 6 are what `Play.normalize` (removed with `repair`) did, so the new code keeps the two interpretations the author reached while repairing plays. Case 6 is the one that existing code calls `updateCount`. It is decided that a count that drops while the date moves forward is a reset followed by plays, so the song's total keeps growing across the reset. Cases 5 and 7 are among the ones it drops with an `invalid...` check, which stops the song's fold at that observation. The difference is that here a dropped observation does not abandon the song. It either leaves the baseline alone (5, 9) or moves it down (7), so the next snapshot is compared with something real, and a reset or a lost date no longer makes the later plays invisible.

A play is a delta. Snapshots are not one per play, so a song can be played several times between two of them. The row has the last known date, and the earlier plays of that delta are in the time between the previous date and this one. This is the shape the author describes, and it replaces the row-per-play shape that the finer granularity would have given.

#### Worked examples

Cases 3 to 9 start from a song with a baseline of 40 plays, last played Mar 1. Cases 1 and 2 start from a song the archive has not seen.

| # | What the next snapshot shows | What the fold does | Total after |
|---|---|---|---|
| 1 | First seen, 12 plays, last played Feb 3 | Add 12 plays at Feb 3. | 12 |
| 2 | First seen, 12 plays, no date. Later: 12 plays, Feb 3 | No play at first. When the date appears it is case 4: add 12 plays at Feb 3. | 0, then 12 |
| 3 | 40 plays, Mar 1 (or no date) | Nothing. | 40 |
| 4 | 43 plays, Mar 9 | Add 3 plays at Mar 9. | 43 |
| 5 | 43 plays, no date. Later: 44 plays, Mar 12 | No play at first, and the baseline stays at 40. Later it is case 4: add 4 plays at Mar 12, which include the 3. | 40, then 44 |
| 6 | 3 plays, Mar 9 | A reset, then 3 plays. Add 3 plays at Mar 9. The baseline becomes 3, Mar 9. | 43 |
| 7 | 3 plays, no date (or Mar 1) | No play. The baseline becomes 3, Mar 1, and the finding keeps the 3. Later: 5 plays, Mar 12. That is case 4: add 2 plays at Mar 12. | 40, then 42 |
| 8 | 40 plays, Mar 9 | No play. The baseline date becomes Mar 9. | 40 |
| 9 | 40 plays, Feb 20 | Nothing. The baseline stays. | 40 |

A count that Music drops to 0 while it keeps the date is case 7, and the baseline becomes 0, Mar 1. The next real play, a count of 1 on Mar 9, is then case 4: it adds 1 play, and the total goes from 40 to 41. A reset to 0 on a later date (case 6) adds 1 play and the baseline becomes 0, so the next play is added too.

### Shared play dates ([#929](https://github.com/bolsinga/itunes_json/issues/929))

Two songs can have one date. The fold stores the dates as they are. Moving a date (for example back by the summed durations of the tracks before it) would invent data, and the largest groups, 74 tracks on one second in 2007, would move by hours. The schema drops `UNIQUE(date)` and keeps `UNIQUE(itunesid, date)`. Ordering plays by `(date, itunesid)` is stable. A view lists the shared dates so they stay visible, and each one is a `sharedPlayDate` finding.

### Date added and date released

These cannot be edited in Music, and Music may reset them, so the history decides (RFC 0002 reaches the same rule for repair).

- **`added`:** the first non-empty `dateAdded` the track had, in tag order, except for a purchased track (below). Later values that differ by more than the quirk are a `dateAddedChanged` finding. The same change is not written again while the date is the last one written up to the quirk, because Music moves every date by an hour at a daylight saving change and the change would be written at each one.
- **A purchased track keeps its latest date added ([#988](https://github.com/bolsinga/itunes_json/issues/988)).** For a track whose `kind` starts with `Purchased` or `Protected` (the older store purchases), a `dateAddedChanged` change also replaces the date in `added`, and the next change is compared with the new date. The assumption is that Music corrects the date added of what it sold, so the newest one is the better one. It is not kept if the song has a play dated before it, because then it is a reset (a re-download or a bulk re-add) and not a fix: the first run had 21 such songs, 19 of them reset to `2009-02-09T06:08:50Z`, whose plays go back to 2005. A track that is not purchased (imported files) keeps the first date, because its changes are resets by a bulk import or a replaced file, and the first date is the original. The change is still a finding and a `dateaddedchanges` row, whose `kept` is the date added that was kept until then and `adopted` says whether `now` became the date added. The first play is the earliest `plays` row of the song (`ArchiveState.firstPlayDates`), and it is loaded from the database like the other state.
- **What the changes are ([#988](https://github.com/bolsinga/itunes_json/issues/988)).** In the first full run, 648 `dateAddedChanged` findings are 506 that differ by 1 to 6 seconds, 56 by an hour less a few seconds, and 86 by a day or more (the real resets). The snapshot `2024-03-31` has 640 tracks whose date added changed, with almost no other field changed on them, so it looks like Music recomputing the date added at a daylight saving change, and not an edit by a person. What the seconds are is not known, so `compareQuirk` is not widened. Each change that is written as a finding also has a row in `dateaddedchanges`, to find out more: the tag, the song, `kept` (the date added kept until then), `previous` (the date of the song's last change, or `kept`), `now`, `shift` (`now` minus `previous` in seconds), `hours` (the shift in whole hours, rounded) and `residual` (what is left, in seconds), and `datemodified`, `kind` and `tracktype` of the track in that snapshot, and `adopted`, to see whether the track was touched. The `dateaddedchangebatches` view counts the rows by tag and class (`seconds`, `hours and seconds`, `hours` and `other`), so a rewrite of many tracks at once is one row.
- **`released`:** the first non-empty `releaseDate` in tag order. A track with none has no row, as today.

### Date fidelity

It is decided that no timing fidelity is lost from the source data.

- **The archive stores dates verbatim.** A play date, a date added and a date released are written as the snapshot has them, as the same string. They are not parsed and written back, rounded, shifted or normalized. The quirk and the cases above only decide which observation counts. They never change a stored date.
- **Dates are ISO 8601 strings,** as RFC 0001 documents, and are read with that standard's definition.

**The DST shift (#328) is a bug in Music, and nothing here can fix it.** An unchanged date from the library moves by one hour when daylight saving time starts and ends, and the history has moves of up to 4 hours. The history already recorded those values. The archive does not try to correct them. A date that moves by 1 to 4 whole hours with the same count is read as the same date (case 3), so a shift does not add a play. A larger move or a part hour is not a quirk, and is a finding (case 8 or 9). The stored date is the one from the first observation, verbatim, and the later shifted values stay in the history. A case 3 observation does not write a finding, because it would add one for most played songs at every change.

### Findings

A finding is `(tag, persistentID?, code, detail)`. They are written to a `findings` table in the database in the same transaction as the rows that caused them. The codes above are the first set:

- `invalidTrack`, `duplicatePersistentID`, `sortNameConflict`, `sharedPlayDate`, `dateAddedChanged`, `playBeforeAdded`, `albumSplit`, `compilationFlagMismatch`, `duplicateTrackNumber`, `discNameMismatch`, `albumTitleVariant`, `sortNameFilled`, `artistRemoved`, `albumRemoved`
- `noPlayDate`, `countUpDateNotForward`, `countReset`, `countDecreased`, `dateForwardNoCount`, `dateBackward`

**Nothing is dropped without a record.** Every observation that the fold does not apply in full writes a finding. That is every case in the play table except 1, 3 and 4. Case 3 is the same as the state, so there is nothing to record.

- **What a finding holds:** the tag, the state before (`seencount`, `seendate`), the observation `(c, d)`, and what the fold did (the plays added, and the new state). This is what is needed to apply the observation differently later. It is also written to the log when it is written.
- **Cases that add a play:** case 6 adds plays, and its finding says how many. In the example above, the finding says `countReset`, with the state `(40, Mar 1)`, the observation `(3, Mar 9)`, and the 3 plays added.
- **Cases that add no play:** cases 2, 5, 7, 8 and 9 add no play, so their findings are the only place that observation is kept.
- **Case 7 is decided to stay log-only.** A count that drops while the date does not move forward adds no play. The lower count and its date are kept in the finding, so no data is lost at this point. The history is not changed either, so a later rebuild can read the same snapshots with a different rule. The first full run shows how many case 7 findings there are before that is revisited.
- **Case 5 is decided to stay as it is ([#1017](https://github.com/bolsinga/itunes_json/issues/1017)).** A count that rises while the date does not move is Music updating the count before the date, and the next date move adds the plays, as in the example above. Nearly every song with a case 5 finding is caught up later, with an archive total equal to Music's count. A song that is not has a play with no date, so it has no row in `plays`. A play without a date is not modeled as a pending play, because counting a rise at once would count it twice for the songs that catch up.
- **A run notices a change in how Music behaves.** `archive` prints `Notices:` after the findings. It is only a line for the person who runs it, and no rule depends on it. A notice is printed for a new `countReset` or `dateForwardNoCount` finding, for a snapshot with many `countDecreased` findings (`ArchiveNotices.bulkDropThreshold`), and for the songs whose count in Music is above what the archive has seen. The first two are for an update only, because a rebuild writes every finding again.
- **No repeats.** A finding about a song is not written again when the song's last finding with the same code has the same detail apart from the tag. For a play finding, dates in the detail that are the same up to the quirk count as the same, so a date that Music moves by an hour at a daylight saving change does not make a new finding. A finding that is not about a song (an artist or an album) is not written again while the previous snapshot had it, so one that goes away and comes back is written again. Without this, a song that stays in the same state would add a finding for every snapshot, which is 1,611 rows for each of the 132 tracks with year 0. The first one is kept, with the tag where it began.

The same codes are the validation of the newest `itunes.json`. After `backup` writes and commits a snapshot, the checks that need no state (`invalidTrack`, `duplicatePersistentID`, `sortNameConflict`, `sharedPlayDate`, `albumSplit`, `compilationFlagMismatch`, `duplicateTrackNumber`, `discNameMismatch`, `albumTitleVariant`, `sortNameFilled`) can run on that snapshot alone and be reported to the person running it. The checks that compare with the previous snapshot need the database state. `backup --report` runs them on the library as it is now, which is what the next snapshot will have, and prints what is wrong in it, grouped so that the data to fix in Music can be found: the tracks with a missing number by album, the duplicate IDs, the albums that split with the tracks that are not like the rest, the albums whose compilation flag and owner disagree, the albums whose album artist is not the artist of their songs (a guest on some of them, or the same people spelled another way, and not an album owned by `Various Artists`, which is the line before; it is only in the report and is not a finding that is written), the songs of one album that have the same track number, the discs of one album that have different names, the albums that have the same title but for a suffix, the tracks that are in the library more than once (the same artist, album, name and track number under different IDs, with the play count of each entry, since the plays of one track are then split or counted twice), and the artists with a sort name on only some tracks. `backup --report` prints the same report for the library as it is now, read through the API like a backup but not written, so the data can be checked before the next snapshot. It needs no archive. The `findings` table cannot say this, because it is a history: a finding is written when it is first seen, and stays after the data is fixed. A finding about an invalid track holds the artist and the album as well as the name. A finding never stops the backup, because the JSON is the record. Findings are kept in the database and written to the log. Showing them in the iTunesJson app, for example as a notification with a count and the first few tracks, is deferred until the archive works. It is decided not to design the app side now.

### Schema changes (amends RFC 0004)

```sql
CREATE TABLE IF NOT EXISTS plays (
  id INTEGER PRIMARY KEY,
  itunesid TEXT NOT NULL,
  date TEXT NOT NULL,
  delta INTEGER NOT NULL,            -- plays since the previous row, last played at date
  count INTEGER NOT NULL,            -- the derived total after this row
  tag TEXT NOT NULL,                 -- the snapshot that showed it
  UNIQUE(itunesid, date),
  FOREIGN KEY(itunesid) REFERENCES songs(itunesid),
  CHECK(length(date) > 0),
  CHECK(delta > 0),
  CHECK(count >= delta)
) STRICT;
CREATE TABLE IF NOT EXISTS playstate (
  itunesid TEXT NOT NULL PRIMARY KEY,
  seencount INTEGER NOT NULL,
  seendate TEXT NOT NULL,            -- '' while nothing has been accepted (seencount is then 0)
  musiccount INTEGER NOT NULL DEFAULT 0, -- Music's own play count, as of the last snapshot that had the song
  FOREIGN KEY(itunesid) REFERENCES songs(itunesid)
) STRICT;
CREATE TABLE IF NOT EXISTS findings (
  id INTEGER PRIMARY KEY,
  tag TEXT NOT NULL,
  itunesid TEXT,                     -- NULL when the finding is not about one track
  code TEXT NOT NULL,
  detail TEXT NOT NULL
) STRICT;
CREATE TABLE IF NOT EXISTS songsgone (
  itunesid TEXT NOT NULL PRIMARY KEY, -- a song that is not in the newest snapshot
  lastseen TEXT NOT NULL,            -- the tag of the newest snapshot that had it
  FOREIGN KEY(itunesid) REFERENCES songs(itunesid),
  CHECK(length(lastseen) > 0)
) STRICT, WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS snapshots (
  tag TEXT NOT NULL PRIMARY KEY,     -- every snapshot that was applied, in the same transaction
  date TEXT NOT NULL                 -- the day in its tag, "2025-01-01" for iTunes-V40-2025-01-01.02, '' if the tag has none
) STRICT, WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS archivestate (
  key TEXT NOT NULL PRIMARY KEY,     -- lasttag, schemaversion, toolversion
  value TEXT NOT NULL
) STRICT;

-- songs (RFC 0004) loses its lastseen column and the CHECK(length(lastseen) > 0) that went with it.
-- Every other column of songs is as it was. songsgone, above, has what lastseen was for.

CREATE VIEW IF NOT EXISTS removedsongs AS
  SELECT s.*, g.lastseen AS lastseen FROM songs s
  JOIN songsgone g ON g.itunesid = s.itunesid;
CREATE VIEW IF NOT EXISTS songlastseen AS
  SELECT s.itunesid AS itunesid,
    COALESCE(g.lastseen, (SELECT value FROM archivestate WHERE key = 'lasttag')) AS lastseen
  FROM songs s LEFT JOIN songsgone g ON g.itunesid = s.itunesid;
```

- **`UNIQUE(date)` is gone from `plays`.** `count` is the derived total, which can differ from Music's count where Music reset it. `plays` stores both `delta` and `count`, so queries that read `plays.count` keep working. They are written in the same insert, and a test checks that `count` is the running sum of `delta`. This is decided.
- **`songsgone` (version 8)** has a row for each song that is not in the newest snapshot: `itunesid` and `lastseen`, the tag of the newest snapshot that had the song. A song gets a row when a snapshot does not have it and the one before did (with the tag of that snapshot), and loses it when it comes back. `songs` no longer has the `lastseen` column, or the check on it. It was set by every snapshot on every song, so every row was written every time, though nothing about almost all of them had changed, and that was the longest part of building an archive. Now a snapshot writes the rows of the catalog that are new or different (see "Update and rebuild"). The `songlastseen` view is `lastseen` as it was, `COALESCE(songsgone.lastseen, archivestate.lasttag)`, and `removedsongs` has the columns of `songs` and `lastseen`. The table is compared by `archive --verify`.
- **`albums.artistid` is the album owner**, not the track's artist (see "Catalog rules"). `songs.artistid` stays the track's artist.
- **`artistids` and `albumids` are removed.**
- **There are no lax flags.** The rules produce data that satisfies the strict schema, so lax is not needed.
- **Music's count next to the derived total (decided).** `plays.count` is the derived total, the plays that the history has. Music's own count is lower for a song whose count Music dropped (682 songs and 3,312 plays in the first full run), and the archive keeps both: `playstate.musiccount` is Music's count as of the last snapshot that had the song, and it is exact, which `seencount` is not for a play that waits for a later date. `lastplays` has `musiccount` next to `count`, and `tracks` has `musicplaycount` next to `playcount`. `lostplays` lists the songs whose derived total is higher than Music's count, with the difference. The derived total stays the default, since it is the listening history. A song whose derived total is lower than Music's count has a play that waits for a later date, and is not a lost play.
- **`snapshots` (version 7)** has a row for each snapshot that was applied, so the number of snapshots of a year is counted from facts and not guessed from other tables. Only a snapshot that changed a play count has a `plays.tag`, and a tag with no changes has no row anywhere else. `date` is the day in the tag's stamp, which is the day the backup was made, so a year of snapshots has no time zone. A tag that is not a structured tag has `''` and is not counted in a year. A stored count for each year was not used, since it is derived from the rows and could disagree with them. The table is `WITHOUT ROWID`, so the text key is the table and there is no second index for it, which measured about 70 KB for 1,600 snapshots against 125 KB with it. The row is written in the transaction of the snapshot, so a refused snapshot has none, and the table is compared by `archive --verify`. An archive of version 6 has no rows for the snapshots it applied, so it has to be built again.
- **`dateaddedchanges`** has the columns that "Date added and date released" lists. Its rows are compared by `archive --verify`.
- **`successors`** has `itunesid`, `successor`, `tag` (the snapshot that linked them) and `carried` (the plays added to the successor). Its rows are compared by `archive --verify`. `lastplays` takes the newest date and the highest total of each song, since a carried row can be dated before the successor's own plays.
- **Schema version.** The archive keeps `schemaversion` (now 9). An archive of another version has other tables, or rows that mean something else (version 9 gives a flagged album of one artist to that artist), so `prepareArchive` refuses it, and the archive has to be built again with `--clear`.
- **Views.** `lastplays` and `tracks` keep their meaning, except that `tracks` leaves out a song that has a successor. `removedsongs`, `songlastseen`, `sharedplaydates`, `playsbeforeadded`, `dateaddedchangebatches` and `finalsuccessors` are new. The SQL is in `ArchiveSchema.swift`, and `Database.prepareArchive()` creates it and turns on foreign keys for the connection.

### Update and rebuild

`archivestate.lasttag` is the newest tag applied. An update applies the newest tag in one transaction that also writes `lasttag`. It refuses a tag that is not newer than `lasttag`. A rebuild starts from an empty database and applies every tag, oldest first, in the same way. The tags are ordered by their date, as `archive` orders them today.

The catalog is written as changes. The `Database` that writes keeps what `artists`, `albums`, `songs` and `songsgone` have in memory (`CatalogMirror`), read from the tables when the first snapshot is written, so an update and a rebuild start from what the database has. A snapshot writes the artists, albums and songs that are new or different, the songs that are not in it but were in the one before (into `songsgone`), and the songs that came back (out of it). New rows are written in the order they always were, so they get the same ids. What a transaction changed in the mirror is applied after it commits, so a snapshot that fails leaves the mirror as it was. An album or an artist can be unused only when a song moved to another one, so only then are the unused ones looked for and removed, and removed from the mirror.

The album findings of a snapshot are functions of its reduced tracks and nothing else, and they are written in a fixed order (the catalog's, then the album split, the duplicate track numbers, the compilation flag, the disc names, the title variants, the date added's and the plays'), since the `findings` table has an autoincrement id that `--verify` compares. Where two album rows differ only in the compilation flag, the one without it is first. They are worked out from the albums of the snapshot, grouped once from its tracks (`AlbumIndex`), and not from each track, which gives the same findings in the same order.

The changes of a snapshot come from the state in memory and do not read the database, so the changes of the next snapshot are worked out while the transaction of the one before is written, with at most one transaction in flight. The archive is always the snapshots up to one tag. When a run fails or is cancelled, the transaction that is in flight finishes or rolls back as a whole, so what is left is the snapshots up to the last one that was handed over, and an update starts again from `lasttag`. If the source fails after a transaction failed, the error of the transaction is the one reported, since it is of the earlier snapshot.

Updates come from a separate `archive` run, and `backup` stays as it is. This is decided. A verify mode (`archive --verify`) rebuilds every snapshot up to the archive's `lasttag` into a temporary file and compares every column of every table with the archive, except the tool version, and it lists the rows that only one of them has. Once that is trusted, `backup` can get an option that runs both in one go.

An update reads the state it needs from the database (`Database.loadArchiveState()`). Almost all of it is in the tables: the play state, the derived totals, the first dates, which songs are gone (`songsgone`), the owner of each play date, and the last finding of each song and code. Three things are not, and `archivestate` keeps them: the findings that are not about a song that the last snapshot had (`activefindings`), the required numbers of a song that has no row because it never had all of them (`partialattributes`), and what a song that has no row has shown (`pendingtracks`). They are written in the same transaction as the snapshot. A rebuild and an update must give the same database. That gives a check for the period the author wants, when the repository and the database are both updated each day: build the database again from the whole history into a temporary file and compare every table with the updated one. A difference means a bug in the rules or in the step.

### Invalid tracks

A track that is excluded for an `invalidTrack` finding has no `songs` row, so it cannot have `plays` rows, and its plays are not folded. Its older snapshots stay invalid when the author fixes it in Music, so folding only the snapshots where it is valid would count all its plays as one row at the date of the fix, and the earlier play dates would not be in the archive. This is decided: keep and replay. While a track is invalid, the archive keeps what it shows, only when that changes (its play count and play date with the tag of the snapshot, and its first date added and release date). `archivestate` holds them (`pendingtracks`), so an update has them too. When the track gets its first valid snapshot, they are folded first, in order, and each play and finding keeps the tag of the snapshot that showed it, and then the new snapshot is folded. A rebuild and an update give the same result, and no rebuild is needed after a fix. A track that is never fixed keeps a few observations in the state and adds no row. The first full run has 161 tracks that were invalid in some snapshot, and about 150 of them are invalid in the newest.

### The step, in code

The fold is a plain Swift function, so it can be tested without SQLite or git.

```swift
struct PlayObservation: Sendable { let count: Int; let date: String? }
struct PlayState: Sendable { var seenCount: Int; var seenDate: String }
struct PlayStep: Sendable {
  let state: PlayState
  let play: (date: String, delta: Int)?
  let finding: FindingCode?
}

func foldPlayObservation(_ state: PlayState?, _ observation: PlayObservation) -> PlayStep
```

A snapshot step reduces the snapshot (one entry per ID), compares each track with its state, and gives the rows to write. It holds the states of about 16,000 songs in a dictionary and writes only the rows that change. A rebuild reads one snapshot at a time, so memory no longer grows with the length of the history. The snapshots can still be decoded in parallel, but they are applied in tag order, with a small bound on how many wait.

### The flat databases

Each snapshot does not become a flat database on the way to the archive. The step reads the decoded `[Track]` directly. That removes the in-memory database per tag and the SQL strings, and the rules can be tested with a few `Track` values. The flat format, a way to study one snapshot with SQL (`batch --flat`, `query`), was removed with those commands.

### What happens to the existing commands

- **`archive`:** new implementation, same name (done). Its SQL constants, `Database.archive(into:)` and its `--lax-schema` option are gone, and the step is the default. The lax flags, the `artistids` and `albumids` tables and the rest of the old normalized and flat schema (RFC 0004) were removed later, with the database outputs of `backup`.
- **`patch` and `repair`:** not needed to build the database, and removed (done), together with `backup --patch-url` and the corrections file. What they did for the database moved as follows:

  | What repair does | In this design |
  |---|---|
  | Library fixes (titles, track and disc numbers, years, durations, artists) so old snapshots pass a strict check | Not needed. The attributes come from the newest data. |
  | `replaceDateAddeds`, `replaceDateReleased` | The `added` and `released` rules above. |
  | `replacePlay` | The play fold. `Play.normalize` was replaced by the same cases, and is removed. |
  | `replace-persistent-ids` | No equivalent. A song that is gone is linked to the one that replaced it (`successors`), and its plays are carried. See the open questions. |

- **`batch` and `query`:** removed (done), because the archive is the way to look at the data. What they showed that the archive does not store, such as rating, skip count and bit rate, is still in the history. A field is added to the archive when it is needed, as `genre` was.
- **`backup`:** unchanged. Once the archive is trusted it may gain an option that applies the new snapshot to the database after committing it.

## Plan for each Data issue

Each open issue labeled Data has a plan. They fall into four kinds.

| Issue | Kind | Plan |
|---|---|---|
| [#921](https://github.com/bolsinga/itunes_json/issues/921) `archive` fails on `artistids` | Removed by the design | No `artistids` table and no rename. Sort names come from one snapshot. |
| [#941](https://github.com/bolsinga/itunes_json/issues/941) (closed) sort name on some tracks only | Handled and logged | The sort name is filled in from the other tracks, and each case is a `sortNameFilled` finding, to learn whether it is worth fixing. |
| [#924](https://github.com/bolsinga/itunes_json/issues/924) duplicate persistent IDs | Handled and measured | One entry is kept, and a `duplicatePersistentID` finding is written. In the three IDs that were examined only one copy has plays, and it is the one that is kept (see "Open questions"). |
| [#929](https://github.com/bolsinga/itunes_json/issues/929) shared play dates | Recorded as found | Dates are stored verbatim, and each shared date is a `sharedPlayDate` finding. |
| [#328](https://github.com/bolsinga/itunes_json/issues/328) DST shift | Not fixable here | A bug in Music. The history has the values, and the archive reads a shift of 1 to 4 whole hours as the same date. |
| [#935](https://github.com/bolsinga/itunes_json/issues/935) year 0, [#936](https://github.com/bolsinga/itunes_json/issues/936) no track count | Fix it in Music | The track is excluded and reported until the next snapshot is good. |

**Fix it in Music.** #935 and #936 are a class of issue whose fix is to correct the track in the Music app, so that the next snapshot is good. The archive does nothing special for them beyond the `invalidTrack` finding. Any that are left in the library are listed by `backup --report`. When a track becomes valid its history is folded, with no rebuild (see "Invalid tracks").

## Alternatives considered

- **Keep repairing the data.** It rewrites tags, each problem needs a repair type, and it does not decide how a reset or a lost date is treated.
- **Fix the archive SQL one problem at a time.** Each fix (for example #921) adds more SQL that is hard to review and has no tests. The rules are clearer as a Swift function.
- **Make every snapshot a flat database, then fill the archive from them.** This is what the old `archive` did. It costs memory for every snapshot and keeps the rules in SQL, and the flat database adds nothing the decoded tracks do not already have.
- **Shift duplicate play dates.** The branch behind the comment on #929 did this. It invents dates, and the choice of which track keeps the date is arbitrary.
- **Use NULL for unknown values.** RFC 0004 explains why not: a `CHECK` accepts NULL and `UNIQUE` treats NULLs as distinct, which would hide the problem the finding reports.

## Risks

- **A play 1 to 4 whole hours after the last one is read as the quirk.** If a song is played again 1 to 4 whole hours later, to the second, with a higher count, it is case 5. The baseline does not move, so the next good observation counts the play, a little later than it happened. It is not lost. Shifts of other sizes are not read as the quirk, and show up as `dateForwardNoCount` and `dateBackward` findings. The first full run lists them, to learn whether the rule needs to be wider.
- **Case 7 counts no plays.** When a count drops and the date does not move forward, the fold adds no play, so any plays at the lower count are not in the total. The observation is kept in a `countDecreased` finding, and the history still has it. The findings show how often that happens, and the rule can change before the next rebuild.
- **Case 6 can add plays that did not happen.** If a drop in the count is a glitch and not a reset, the fold adds the lower count as new plays. Each one is a `countReset` finding, so they can be listed and checked.
- **The newest data is trusted.** An edit in Music applies to the whole history. This is the aim, and the history keeps the old values.
- **The derived `count` is not Music's `playCount`.** They differ for a song that was reset. The `countReset` findings list them.
- **Two copies of one ID.** The rule picks the original file. In the three IDs that were examined, only that copy has plays. For the other two it is not known whether both copies record plays.

## Verification

The rules were untested on the full history, so these were run first, on 2026-11-28 (1,684 snapshots, 15,849 songs). They stay as the way to check a change to the rules, and a rebuild after one.

1. **Findings by code.** The most common are `sharedPlayDate` (685), `countDecreased` (681), `dateAddedChanged` (648), `countUpDateNotForward` (275), `invalidTrack` (163) and `dateBackward` (123). `countReset` is 4 and `dateForwardNoCount` is 1. `archive` prints the counts after each run.
2. **Derived `count` against Music's `playCount`.** For the 14,610 songs in the newest snapshot that have no `countReset` or `countDecreased` finding, 14,608 are equal. One has a carried play from an old ID (#983). The other, "Leader Of The Pack", had its count go from 3 to 4 with no new play date, and that is a `countUpDateNotForward` finding.
3. **An update equals a rebuild.** `archive --verify` does this for every snapshot, and it passes: the archive is equal to a rebuild of all 1,684.
4. **The five duplicated IDs.** Done for three of them (see "Open questions").
5. **Candidates for a changed ID.** `archive --id-changes` (hidden), which reads every snapshot, lists them. See "Open questions".
6. **`plays.count` is the running sum of `plays.delta`.** It holds for every song.
7. **`albumSplit` by reason.** There are 3 left: 2 where the owners of a compilation differ and 1 where one owner has several variants.
8. **`invalidTrack` in the newest snapshot.** Some tracks were still invalid. They are fixed in Music (see "Fix it in Music").
9. **`sortNameFilled`.** There are 8, so the report is kept (#941).
10. **Fixtures with a known problem.** The Neil Young sort name (#921) and a duplicate ID (#924) are in the tests.

## Open questions

1. **Duplicate persistent IDs.** Do both copies record plays? If they do, keeping the original copy ignores the plays of the other. The first full run compared the entries of each of the five IDs in every snapshot. In three of them, "Hey Ya!" (13 plays), "All That Jazz/Happy Death Men (Non-Album Track)" (13) and "Jets (Cupid's Kiss Vs. the Psyche of Death) [2-Track Demo]" (15), one copy has all the plays and the other has a count of 0, and the copy that the rule keeps is the one with the plays. So the archive totals are right and no plays are ignored. The other two, "Everything Hurts" and "Making a Break", have entries that change file size over time, three different sizes each, with play counts that differ between entries. It was not worked out whether both entries record plays. They had year 0 in the snapshot of that run, so they were pending and had no rows, and the kept entry's observations are folded in once the year is valid. Still open for those two: whether the dropped entry had plays that the kept one does not. The `duplicatePersistentID` findings name both entries with their `dateAdded` and `size`, so they can be checked.
2. **A track whose ID changes (decided).** The design had no equivalent of `replace-persistent-ids`, and a hand-kept alias list was considered. It is not added. Joining the history of one track is done in the archive step instead (#983, "A track that is more than one song"), and `archive --id-changes` lists the candidates that are left: one ID that is gone from the newest snapshot, and a different ID with the same artist, album, name and track number that starts within 3 snapshots after it, counting only the first such successor. The first full run found 69. 66 of them are the 11 tracks of U2's "Songs of Innocence", which were removed and added again 6 times from 2015 to 2023, each time with new IDs, and none of them has plays. The other 3 are "Unwrapped, Ungiven" by Spent, "Jane Says" by Jane's Addiction and "Tumbling Tumbleweeds" by Michael Nesmith & The First National Band.
3. **Nightly update.** `archive` can add the snapshots since its last run, but `backup` does not call it, so the archive is only as new as the last time `archive` was run. RFC 0003, "The Future goal", has the same question.
