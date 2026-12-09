# RFC 0009: Collection Analytics

Status: Draft (2026-12-08). Nothing in it is built. It depends on RFC 0005 (the archive, which has the date added of every song), RFC 0006 (the `iTunesArchive` API), RFC 0007 (the window) and RFC 0008 (the history, the policy, the shared store and the charts that this one repeats).

## Summary

RFC 0008 looks at when songs were played. This looks at when they were added to the library, with the same charts, one for one. The date added is data that the archive already has for every song, and it has none of the problems of a play date.

- **When the collection grew.** Songs, albums and artists added by year, by month and on a day.
- **What was added on this date** in every year of the history.
- **Who was added the most** over the years, and the year by month and the year to date of it.
- **A calendar of additions**, which shows the days of a big import as what they are.
- **Added and played side by side**, once both exist: what was added in a year and what it was played as.

The work is a second history in `iTunesArchive` that the charts of RFC 0008 already know how to read, a switch in the window between the two, and the wording that goes with it. There is no new statistics, and no estimate.

## The data

`added` has a row for each song: its `itunesid` and the date added, a time to the second (`2013-01-01T00:00:00Z`). RFC 0005 says what the date is: the first non-empty date added that the song had, except for a purchased track, which keeps its latest.

### A date added is complete

A play has a time only when a snapshot caught it before the song was played again, and RFC 0008 spends a step estimating the rest. A date added has no such problem. The first snapshot has the date of every song that was in the library, however long before, and a song that arrives later has it in the first snapshot that has the song. So every song has a date added, in every year, whatever the snapshots around it were like. On the author's archive 15,981 songs have a row in `added`, and 15,981 songs are in the archive. Nothing here is dated to a gap, so nothing is estimated and nothing is marked as not placed.

### What the author's archive has

Songs by the year they were added:

| Year | Songs | Year | Songs | Year | Songs |
|---|---|---|---|---|---|
| 2003 | 4,129 | 2012 | 208 | 2021 | 204 |
| 2004 | 2,731 | 2013 | 406 | 2022 | 308 |
| 2005 | 721 | 2014 | 401 | 2023 | 415 |
| 2006 | 563 | 2015 | 503 | 2024 | 454 |
| 2007 | 432 | 2016 | 144 | 2025 | 704 |
| 2008 | 506 | 2017 | 359 | 2026 | 470 |
| 2009 | 1,171 | 2018 | 152 | | |
| 2010 | 342 | 2019 | 158 | | |
| 2011 | 166 | 2020 | 334 | | |

Albums have a first added year too (the year of the earliest song of the album), and so do artists:

- **Albums**, first added: 361 in 2003, 222 in 2004, 119 in 2009, 64 in 2025, and between 12 and 65 in the other years.
- **Artists**, first added: 178 in 2003, 244 in 2004, 109 in 2009, 45 in 2024, and between 3 and 42 in the other years.

### Imports

A big part of a library comes in on a few days, and a chart of days or months is set by them:

- **2003-12-15** has 3,710 songs, which is the library as it was imported, almost a quarter of all of it.
- **24 days** have more than 100 songs each, and have 7,540 songs between them, close to half. They are the other imports (2004-08-21 has 318, 2009-12-25 has 209, 2014-07-28 has 157).
- **A month** can be one day: in 2024, 235 of the 454 songs were added in July.

Without a rule, the bar of 2003 flattens every other year, and the calendar of 2003 has one dark cell. So an import day is a day with at least `importSize` songs (100 to begin with), and a chart says it. The chart splits each bar into the songs of the import days and the others, with the first in stripes as the estimate is in RFC 0008, so that it is not only a color. The scale is set by the others, and a bar that goes past it is cut with its number.

### Dates that are not what they seem

- **A date added that changed.** Music moves dates: the archive has 650 `dateAddedChanged` findings. In the first full run (648), 506 differed by a few seconds, 56 by about an hour (daylight saving) and 86 by a day or more (a file added again, or a bulk import). `added` keeps the first date, so a song that was re-added is where it first was. The shifts of an hour put a song on the wrong day only at midnight, and that is left.
- **A play before the date added** (RFC 0005, `playBeforeAdded`) means that the date was reset. The archive has 6 such songs. Their date added is not the real one, and is used as it is.
- **A song that a successor replaced.** The same track under another ID has its own, later, date added, and counting both is counting the track twice. The collection history has the songs that are not replaced (as the play history does) and gives each the earliest date added of the chain that ends in it, which is the date that the track first came in. The archive has 93 replaced songs.
- **A song that was removed from the library** still has its row. 97 songs are not in the latest snapshot. A chart of what was added counts them, since it is a history of additions. A later option shows only what is still there.

### Albums and artists

A song has one date added. An album has the date of its earliest song, and an artist has the date of the earliest song of the artist. What is counted in a year is usually a number of songs, since an album arrives with all of its songs on one day and counts as one album on that day. The charts can count songs, albums or artists, and a ranking of artists or albums is by the songs that were added.

### The day

A day is midnight to midnight in the time zone of the policy, as in RFC 0008. A date added is a UTC time, so the day is worked out in Swift, and a change to daylight saving has a day of 23 or 25 hours.

## The idea: a history of additions

The history of RFC 0008 is a value in columns with one row for each play: its time, its song, how many plays, and tables of songs, albums and artists. Every analysis there is a function of those columns. A history of additions is the same value with one row for each song, at the time it was added, and one play in each. Then the months, the ranking, the grid, the year to date, the calendar and the day of RFC 0008 all work on it as they are, and the only new code is how it is read and what the charts say.

- **The reader.** `ArchiveReading` has `additionsHistory()`. It has no policy of its own: the songs are the same whatever the start of the history is, and the reports cut the range as they cut the plays. `ArchiveStore` reads the songs that are not replaced and their earliest date added, with the albums and artists, in one transaction, as `listeningHistory(policy:)` does. A reader that has none gets an empty history from a default. The date added to the second is kept, and the songs are in the order of their dates.
- **The value.** It is a `ListeningHistory` made from the rows of `added`, so there is one value and one set of tests. `datedPlays` is the number of songs, and nothing is undated, so `undatedPlays` is 0. A function of the history that says "plays" says what it counts through a measure, which is what the charts need to name.
- **The store.** `ListeningHistoryStore` keeps the additions history as one more entry beside the histories of the plays, with the same sharing of reads and the same failure rules.

## The charts

Each chart of RFC 0008, Step 1, and By Year of RFC 0007, has a twin. The twin is the same view with the wording and the history changed, so that a fix to one is a fix to the other.

| Of the plays | Of the additions |
|---|---|
| **By Year** (plays, play time) | Songs added by year, and the hours of music that they are (their duration). The import days are striped in each bar. |
| **By Month** | Songs added in each month of a year. |
| **On This Date** | For a month and day, a section for each year with the artists, albums or songs added on that date. A day with an import says so. |
| **Over Time** (the most played, by year and by month) | The artists or albums with the most songs added, by year, and by month of a year, with the place of each among all of the period. |
| **Grid** (a year by month) | Rows of the artists or albums with the most songs added in a year, and a column for each month. |
| **To Date** | The songs added from January 1 through a day, in each year, to see this year against the others. |
| **Calendar** | The days of a year colored by the songs added, with the import days marked, and no day that has no data, since every day has. |

What is different, and what stays:

- **No estimate and no start.** A play chart starts at a year, because the years before have snapshots that are far apart. The date added is as exact in 2003 as in 2026, so the twins use all of the history, and the setting of the start of the history is for the plays. Whether a person should be able to start them later is an open question.
- **The counts are small.** A year has hundreds of songs, and a day has a few, so a rank of a day is more tied than a rank of a play. The ties go to the title and the index as in RFC 0008.
- **Imports.** The charts that add up a period (by year, by month, to date) stack the import days as above. The charts that rank (over time, the grid) count the songs of an import in the artist as any other, and say that a year had one. The calendar and a day show an import as an import.

## The window

The reports of RFC 0007 and RFC 0008 are in one picker of eight. The twins make it sixteen, so they do not get a segment each. The window has a second control, **Played** and **Added**, above the picker of the report, which changes the history that every report shows. A report that has no twin (Top) stays as it is. It is a `@SceneStorage` value for the window, with its own key, and the wording of a chart (`plays`, `songs added`) comes from it, as does what a tooltip, a note and the Markdown say.

## Steps

Each is its own pull request, as in RFC 0008.

1. **The history of additions.** `ArchiveReading.additionsHistory()`, the query, the history made from the rows, the earliest date of a chain of replaced songs, and tests on a fixture and on the real schema. No chart.
2. **The switch, and By Month.** The Played and Added control, the measure for the wording, and By Month as the first twin, since it is the smallest.
3. **Imports.** The import day, the split of a bar into the import and the rest, the cut of a bar that goes past the scale, and the mark in the calendar and on a day.
4. **The other twins**, one pull request each: By Year with its hours, On This Date, Over Time, the Grid, To Date and the Calendar.
5. **Added beside played.** The plays of a year by the year that the song was added in (the songs that are new, the year before, and the older ones), which is the discovery and comfort of RFC 0008, and the plays before and after a song's first play. This needs both histories at once, and is the first thing that does.

## Testing

- **Known answers.** A fixture library with songs added on known days, a day of an import, a replaced song and a removed one, and the counts of each chart worked out by hand.
- **One value.** A test that the history of additions gives the same result through the functions of RFC 0008 as a fixture of plays with the same rows does, so that the twin is not a second implementation.
- **The real schema.** The query is run on an archive that the engine wrote, as the query of RFC 0008 is, and the counts are those of SQL.
- **Views.** A `#Preview` for each twin with a fixture, and the empty state of each, as in RFC 0008. A color is never the only difference (an import is striped).

## Open questions

- **The import size.** 100 songs a day finds 24 days on the author's archive. It may need to be a share of the library, or a setting, for a library that is smaller or that grows by albums.
- **Removed songs.** Counting them is right for a history of additions and wrong for "what is in my library". Whether one chart should have a switch, or all of them, or none.
- **The start of the history.** Whether the twins follow the setting of the app, which begins at 2015, or have all of it and a setting of their own.
- **An album added over days.** An album whose songs arrived on different days counts at its earliest. The median is another choice, and which is better depends on how the albums were bought.
- **Purchased tracks.** They keep their latest date (RFC 0005). If that date is a re-download and not a correction, it puts an old song in a recent year. The archive cannot tell the two apart yet.
