# RFC 0008: Listening Analytics

Status: Draft (2026-12-08). Step 1 is built: `ListeningHistory`, the policy, the reader method, the shared store, and the charts (plays by month, on this date, most listened to over time by year and by month, a year by month, the year to date and the calendar). The estimate (Step 2) is built for the plays per year and the months, and not for the days. Step 3 is built: its analysis (`risingAndFalling`), its report (Changes), the baseline a year earlier and the long run (Drift). Steps 4 to 6 are not built. Step 7 has its history of additions (`ListeningMeasure`, `additionsHistory(timeZone:)`) and the Added report with its Years and its Calendar, with the days added in bulk. It depends on RFC 0005 (the archive), RFC 0006 (the `iTunesArchive` API) and RFC 0007 (the window).

## Summary

Look at the plays in the archive the way a time series is looked at, and answer questions the top lists cannot.

- **What is listened to the most over time**, and what is rising and falling.
- **Per year and year to date**, what was listened to, month by month.
- **How likely it is** that a day has a listen to an artist or an album.
- **What was listened to on this date** in every year of the history.
- **The life of an album**: it is played a lot when it is added, and then less. How fast, which albums fall and do not come back, which persist, and which are gone back to again and again.
- **Sessions**: what is played one after the other, and which albums are played through.
- **A prediction** of what will be listened to next, kept only if it beats the obvious guess.
- **When songs were added**: the same charts by the date added, which is complete for every song and needs no estimate (Step 7).

The work is a library API in `iTunesArchive` that works on the plays (and, in Step 7, on the dates songs were added) and gives plain values, and charts for the window in `iTunesUI` (Swift Charts). Commands for `tunes` can use the same API later. No statistics package is added: the small set of methods that is needed is written in Swift, one step at a time, and tested against values worked out elsewhere.

## The data

Everything comes from the tables RFC 0005 writes: `plays` (`itunesid`, `date`, `delta`, `count`, `tag`), `snapshots` (`tag`, `date`), `added` (`itunesid`, `date`), and `songs`, `albums` and `artists` for the names.

### A play has a time

`plays.date` is the `playDateUTC` of the song in a snapshot, a time to the second (`2025-06-10T01:09:08Z`). A row with `delta = 1` is one play at that time. Sorted by time, the rows are the order in which songs were played, and the gap between two plays is about the length of the song before it, with a longer gap between sessions. Almost every row in the recent years has `delta = 1` (97% since 2022).

A row with `delta > 1` is plays that happened between two snapshots, and only the last of them has a date. The archive dates all of them at that last play (RFC 0005). That is exact for one play. For the others it piles the plays up at the end of the gap, and with a 4 year gap between snapshots the plays put in the wrong year are about three quarters of all of them (the table in Step 2). This is why 2005 and 2011 look twice as busy as the years around them.

### Resolution

| Years | Snapshots | A play is known to |
|---|---|---|
| 2004–2005 | none; the first one has all the history before it | the last play of each song |
| 2006–2007 | monthly | the last play of each song each month |
| 2008–2014 | one in 2011 and one in 2014 | the last play of each song in a gap of years |
| 2015–2020 | monthly | the last play of each song each month |
| 2021 on | daily or near it | the time, for nearly every play |

So a day-level or session question has an answer only from 2021, a month-level one from 2015 (and for 2006–2007), and a year-level one from the start, once the plays that are not dated are estimated (Step 2).

**A play that is not dated.** A row of `plays` with `delta` of 1 is one play with a time. A row with a bigger `delta` has one play with a time (the last), and `delta − 1` that were played in the time since the snapshot before the one that found them. The archive writes all of them at the last time (RFC 0005), and that puts up to a month of listening on one day. The history keeps the two apart: the row has one dated play, and says how many others there are and how wide their gap is. Without an estimate (Step 1), only the dated plays are placed in a day or a month, and the others are counted and shown as not placed. Measured on the author's archive, from 2015 on, the plays that are not dated are:

| Year | Share of the plays | Gap the plays are in |
|---|---|---|
| 2015–2020 | 5.5% to 14% | about a month |
| 2021 | 2.1% | days to weeks |
| 2022 | 4.4% | mostly up to 2 days |
| 2023 | 8.3% | mostly up to 2 days |
| 2024 on | about 1% | up to 2 days |

So with only the dated plays, a year is honest but low by that share, a month is right from 2015 and its bars are low by the same share, and a day is right from 2022. That is the reason to place only the dated play and not to count `delta` at the last time, which would make a false peak on the day of the last play.

Plays that are not dated are estimated, and Step 2 says how and how well that works.

### The resolution policy

Every analysis is given a policy, and the window has a setting for it:

- **Since.** The first day that is used. The library has no start of its own: the caller gives one, as a date or a year, or all of the history. The window gives it from `ListeningSettings` (a year, which starts at 2015, where the author's snapshots become monthly, and 0 for all of it). It is a setting of the app, kept in `UserDefaults` under one key that the listening reports and the settings window of the app share (Command-comma), and a command takes it as an option when one is added. An earlier start adds the estimated plays and marks them, and a later one uses only what is dated.
- **Estimated plays.** A play is `dated` or `estimated`. A chart shows the two apart (a lighter color or a second series, and a mark that is not only a color) and can leave the estimated ones out. Until Step 2 there are only dated plays, and the others are counted (`undatedPlays`).
- **The day.** A day is midnight to midnight in a time zone, which is the machine's as in RFC 0007's plays per year. Plays are stored as UTC times, so a day is worked out in Swift from the time with one fixed `Calendar`, by the first analysis that needs it (the calendar chart), as the start of the day, a `Date`. A day on a change to daylight saving has 23 or 25 hours, and nothing assumes 24. A later refinement is a listening day that starts with the first song played after a midnight, unless music was playing past midnight the night before, in which case those plays belong to the day before. That needs sessions (Step 6), so it waits for them.

An analysis that counts days (Step 4) or sessions (Step 6) can only be given plays that are dated to the second. The type says so, and it does not take a history with estimated plays.

### The date added

`added` has a row for each song: its `itunesid` and the date added, a time to the second (`2013-01-01T00:00:00Z`). RFC 0005 says what the date is: the first non-empty date added that the song had, except for a purchased track, which keeps its latest. It is what Step 7 charts, and unlike a play it has no resolution problem.

**A date added is complete.** A play has a time only when a snapshot caught it before the song was played again, and Step 2 estimates the rest. The first snapshot has the date added of every song that was in the library, however long before, and a song that arrives later has it in the first snapshot that has the song. So every song has a date added, in every year, whatever the snapshots around it were like. Nothing is dated to a gap, so nothing is estimated and nothing is shown as not placed. "Every song" is every song that a snapshot saw: one added and removed between two snapshots was never seen, and the snapshots before 2015 are far apart.

**Bulk days.** A library does not grow evenly. A large part of it can come in on a few days, such as the day a collection is imported, and a chart of days or months is set by them. Without a rule, the bar of that year flattens every other year, and the calendar of that year has one dark cell. Step 7 has the rule (a day of at least max(100, 2% of the songs already added)) and how a chart shows such a day.

**Dates that are not what they seem.**
- **A date added that changed.** Music moves dates, and the archive writes a `dateAddedChanged` finding for each (RFC 0005): most are a few seconds, some are about an hour (daylight saving), and some are a day or more (a file added again, or a bulk import). `added` keeps the first date, so a song that was re-added is where it first was. The shifts of an hour put a song on the wrong day only at midnight, and that is left.
- **A play before the date added** (RFC 0005, `playBeforeAdded`) means that the date was reset. Such a song is rare. Its date added is not the real one, and is used as it is.
- **A song that a successor replaced.** The same track under another ID has its own, later, date added, and counting both is counting the track twice. The history of additions has the songs that are not replaced (as the history of plays does) and gives each the earliest date added of the chain that ends in it, which is the date that the track first came in.
- **A song that was removed from the library** still has its row. A chart of what was added counts it, since it is a history of additions. A later option shows only what is still there.

**Albums and artists.** A song has one date added. An album has the date of its earliest song, and an artist has the date of the earliest song of the artist. What is counted in a year is usually a number of songs, since an album arrives with all of its songs on one day and counts as one album on that day. The charts can count songs, albums or artists, and a ranking of artists or albums is by the songs that were added. A day is midnight to midnight in the time zone of the policy, as above, and a date added is a UTC time, so the day is worked out in Swift. On a real archive about a third of the songs are on another day in UTC than in the local zone, so a query or a fixture never groups by the text of the date.

## The things that are analyzed

- **Song.** A persistent ID (`songs`).
- **Artist.** A song always has an artist, and a play is of the artist of its song.
- **Album.** All the discs of a multi-disc album are one album. An album is its owner (RFC 0005, "Album owner"), its name, its number of discs and its compilation flag, and an album of one disc also has its track count. The archive has a row for each disc (RFC 0005, "Album identity"), and the history joins them. The track count is left out for a multi-disc album because Music keeps it for a disc: it differs from disc to disc in most albums, and is the total of all the discs on every disc in others.

## The API

All of it is in `iTunesArchive`, and has no SQLite, Charts or SwiftUI in its types.

- **The policy.** `ListeningPolicy` is a `Hashable, Sendable` struct with a time zone and the first moment of the plays (`since`). The zone is kept as the zone of its identifier, so a policy made with the current zone and one made with the one that follows the system are equal, which the cache of the model needs. `since` is given by the caller, as a date or as a year (its January 1 in the zone), and `ListeningPolicy.all()` has all of the history. There is no default in the library. The window gives one through `ListeningSettings`. It has no `Calendar`, which is made when it is needed.
- **The reader.** `ArchiveReading` (RFC 0006) has `listeningHistory(policy:)`, so the window still holds one reader (`any ArchiveReading`) and one test double. A reader that has no plays gets an empty history from a default, as `close()` has a default. `ArchiveStore` implements it: the plays and the names they need are read by five statements in one transaction (`Database.queries`), so they are one state of the archive even when it is updated meanwhile. Reading is on the store, which has the connection, and making the columns from the rows is `@concurrent`, so the store answers other questions meanwhile, and it stops when it is cancelled.
- **`ListeningHistory`** is a value in columns, with one row for each row of `plays`: the time of its dated play as a `Date`, the song as an index, how many plays the row has and the snapshot that found it as an index into the dates of the snapshots. Tables have the songs (ID, name, duration, artist, album), the albums (name, owner, compilation flag, one for all the discs of an album), the artists and the snapshot days (the archive keeps the day of a snapshot and not the time, and a day can have more than one snapshot, which are 0 days apart). `datedPlays` is the number of rows, `undatedPlays` is the sum of `plays − 1`, and `gapDays(at:)` is the days since the snapshot before the row's, which is how wide the gap of its undated plays is (nil for the first snapshot, which has all the history before it). A play with a date that cannot be read, or of a song or a snapshot that is not in the archive, is an error, as a wrong type in any other query is. Step 2 adds the estimated plays beside these, and does not change them: the interval of an undated play is the date of the snapshot before the row's and the time of its dated play. The weights are for then.
- **The analyses so far** are these functions of a `ListeningHistory`, each with a `Sendable` value that has what a chart needs: `playsByMonth(in:now:)` (`YearMonths`), `playsOn(month:day:by:limit:)` (`DatePlays`), `rankingOverTime(by:limit:scope:now:)` (`RankingOverTime`, with `RankingPeriod` and `PeriodRank` for a year or a month, and `RankingScope` for the years or the months of a year), `monthGrid(in:by:limit:now:)` (`MonthGrid`), `yearsToDate(through:now:)` (`YearsToDate`, with `YearToDate` and `MonthDay`) and `yearCalendar(of:now:)` (`YearCalendar` of `CalendarDay`). `years` and `busiestMonth` are for the pickers and the axes. A function that takes `now` says which period is not over yet.
- **Analyses** are functions of a `ListeningHistory` that give `Sendable` values: a series of `(date, value)`, a ranking, a table of albums with their fitted numbers, a forecast with its bands. They are tested without a database and build on Linux, and the views draw them and write Markdown from them, as RFC 0007 does.
- **The model.** An `@Observable @MainActor` model, like `TopListModel`, owns the policy and the results. A change of the policy cancels the load that is running, a fit that takes long runs off the main actor and checks for cancellation, and one that has steps reports its progress as `ArchiveProgress` does. A result is kept for the policy and the counts of the archive, and is dropped when either changes (see the open questions for what that does not notice).
- **SQL.** The plays are read once, and everything is added up in Swift, since the day has a time zone. The statement is `SELECT date, itunesid, delta, tag FROM plays WHERE date >= :since AND itunesid NOT IN (SELECT itunesid FROM successors) ORDER BY date, id`, with the songs that have a plays, the albums, the artists and the snapshots as four more. `plays.date` and `since` are ISO 8601. The order has `id` to break a tie, since a time is shared by different songs. Songs that Music no longer has count, and so do the songs of a compilation, which are grouped by the album row and not by name. No schema change, window function or `unixepoch()` is used, so Linux gets the same result. The query is checked against the real schema by the tests. On the benchmark archive (175 snapshots, to 2021) it reads 27,000 plays since 2015 in 0.2 seconds, and the whole history of 71,000 in 0.3, in a debug build, and the counts are those of SQL. `Database.Row` is a value for each row (a few hundred bytes), which is acceptable for one read of this size. A reader that visits the columns of a row without a `Row`, which takes about 30 lines, is for when a measurement says so.

## Statistics

No statistics package is used. I do not know of one in Swift that is kept up and builds on Linux, and the methods that are needed are small, and each is named under the step that needs it below. Each is written in Swift in the pull request of that step, with a comment that says what it is for in plain words, and is tested against values worked out by another program. Apple's Accelerate could make some of them faster on Apple platforms later.

## The analyses

Each is a step with its own pull request, or more than one. A step gives a function of a `ListeningHistory`, a model for the window, a chart, and tests. A step is kept only if it gives something that is true: a fit or a forecast is scored on plays that were held back, and is compared with the plain guess.

### Step 1: looking, with the dated plays

**Goal.** See what was listened to over time, by year and month, and on a date, with no estimate and no statistics, so these come first. They use the dated plays since the start that the window gives (2015 to begin with), with the history read once as above. In the window the reports share one `ListeningHistoryStore`, which holds the history of the policy and the archive that was asked for last, so a report that opens after another does not read it again, and reports that ask at the same time wait for the same read. A caller that is cancelled does not stop the read, and a read that fails is not kept. The first pull request is the history, the policy and the reader method, with no chart. Each chart is a pull request after it.

**How a chart counts.** Only the dated play of a row is placed, and the others are counted and said ("n plays are not placed"). A ranking breaks a tie by the plays, then by the time of the last play, then by the ID, so the order is always the same, and a thing with no plays in a period has no rank and is not the last. The top N of a chart is fixed from the range that the chart is of (the whole range for the years, the chosen year for its months), so a line does not appear and disappear, and a place below the chart is an arrow at the bottom. A year to date compares the same days of each year, counts February 29 in the years that have it (a leap year has one more day in a window through it or after it, which the notes say), and marks a year whose window is not over yet as so far. A month before 2015, or a year of monthly snapshots, is shown by the month. The current month, which is partial, is marked.

**How.** Charts of totals that are added up from the plays:

- **The most listened to over time, year by year (built).** A line for each of the most played artists or albums of the whole range (5, 10 or 20), with its place among all the artists or albums of each year, so rank 1 is at the top and a line can fall far below the lines of the others. The most played of the whole range are the lines, since that gives a chart that can be read (10 lines, where the 10 most played of each year are 49 on the author's archive); the places are among all of the year, since a place among only the lines drawn would change with the number of lines. A place below twice the number of lines is drawn at the bottom as an arrow, with no number in the chart where numbers run into each other, and the legend says the lowest place of the item ("↓ 87"). The table and VoiceOver have every place. A year in which the item has no dated play leaves a gap in its line. The names are in a legend under the chart, in the order of the plays, with the color, the shape, the line (solid, dashed or dotted) and the plays of each line, and not at the ends of the lines, where they crowd at 10 or 20 lines. Only eight colors can be told apart, so up to 24 lines each have a color and shape pair of their own: the first eight are solid and have each their own color and shape, the next eight are dashed with the colors again and the shapes one along, and the last are dotted. A line looks the same whatever the limit is. Equal plays are ordered by the title, then the index, as in the other reports, and the Markdown table has the plays beside each place so that a tie shows. The plays that have no time are in no place, and the places of a year with 5% or more of them can be one or two off (measured on the author's archive, from 2015 to 2020, the 10 most played artists of a year by dated plays and by all plays share 5 to 10 artists, and only 2 to 6 of the 10 places), so the chart says which years have that, and that the last year is not over. With the pointer on a dot, which is found by its nearest dot within a few points, the dot has a ring and a tooltip says the name of the item, its place and its plays in the period, so a crowded place or an arrow is named. The scales do not change with the data and nothing animates, which avoids a layout warning that the chart of the months had. The start of the history is the setting of the app, which a person changes in its settings window. By month, the chart is of one year: the 12 months are on the axis, the lines are the most played of that year (a line of the whole range would have mostly gaps, and 140 months are too many points to read), and the places are among all of the month. A month has fewer plays than a year, so its places move more, and a line that falls to the arrow for a month and comes back is usual. The notes name the months with 5% or more of their plays not dated, and the month that is not over.
- **Plays by month (built).** The bars of the dated plays of each month of a year, in the time zone of the policy, with the year's plays that have no time said in a caption and not put in a month, and the month that is not over marked. `ListeningHistory.playsByMonth(in:now:)` finds the rows of a month by a search of the times, which are in order, between the starts of the months that the calendar gives, so a day with a change to daylight saving and a leap day are the calendar's. The window has a year picker, the Markdown of the table, and the start of the history from the setting of the app (2015 to begin with). The year before is not drawn beside it yet.
- **A year by month, by artist or album (built).** A grid (SwiftUI `Grid` of rounded rectangles, since the marks of a chart with a category on each side drew thin bars that the names ran into) of the 10, 20 or 40 most played artists or albums of a year, in the order of the year's dated plays (ties by the title, then the index), with a column for each month. A cell has the dated plays of the item that month, as a number on one blue that goes from pale to dark with the square root of the plays, since most cells are small counts and a straight scale would leave nearly all of them pale. The darkest is the busiest cell of the grid, so the scale does not depend on the number of rows. A month with no plays is an outlined cell with no number. The plays of the item in the year are a column at the right, and a row at the bottom has the plays of all of the items in each month, since the rows are only a part of them, both as text and not as cells. The month that is not over says so in its heading, and a caption says how many plays of the year have no time and are in no cell. Each cell is read out with its item, month and plays, and the Markdown has the numbers (0 for a month with none). The window has a year, artists or albums, and the number of rows.
- **The year to date (built).** A bar for each year of the dated plays from January 1 through a day, in the time zone of the policy, with the newest year in the full color and the others lighter, and the plays as text on each bar. The day is a month and a day, and February 29 can be chosen when a year that is shown has one. The plays of February 29 are counted, as a real day of listening, so a leap year has one more day than the others in a window through it or after it, and the notes say which years. A year that has no February 29 is through February 28 when the day is February 29. A window is complete when every day in it has happened. The window of the current year is not when its last day is today or after, and then its bar is lighter and says so far on the bar, in the notes and in the Markdown. The default day is yesterday, so that the window of the current year is complete (today on January 1). The notes say the place of the newest year with a complete window among the years with one, by plays (ties go to the earlier year), and the years with 5% or more of their window not dated. The window has no animation, so that the axis does not change while the bars do. The report says nothing of snapshots, which are how the plays were found and not something that a person looking at the music needs. The items of the windows (a grid of the most played by year) are not built.
- **On this date (built).** For a month and day, a section for each year of the history with the most played artists, albums or songs of that date, and how many plays it has. The date is exact: a dated play has its time to the second in every year, so a date has its dated plays even in years with a snapshot a month. What those years lack is the plays that have no time, and some of them may have been on the date, so each year says what share of its plays are not placed, and a year with no play on the date says so. The date is in the time zone of the policy, and February 29 is only in leap years. The window has pickers for the month, the day (today until chosen) and artists, albums or songs, and the Markdown of the sections.
- **A calendar (built).** The days of a year as a grid of weeks, one column for each and one row for each weekday, in the order of the first weekday of the locale, with the name of a month over the week that has its first day and the weekdays on the left. A day is a cell in one blue that goes from pale to dark with the square root of its dated plays (the busiest day of the year is the darkest), an empty outlined cell when it has none, or a faint cell when it has not happened yet. The day that is not over has an outline. The pointer on a day shows a tooltip, the same view as the charts have, with the date as month and day (such as 11/20) and its plays, and VoiceOver reads the day with its full date. The calendar is of the plays and their times, and says nothing of snapshots: they are how the plays were found (RFC 0005) and not something that the person looking at the music needs, and the plays with no time are said in a caption as in the other reports. The notes say how many plays are on how many days and how many have no time, and the text form has a row for each month, with its days that have plays, its plays and its busiest day, and the busiest days of the year.
- **tvOS** has charts that do not take a touch or a pointer, so it shows them without a selection, or not at all in this step.

### Step 2: the estimate

**Goal.** Make the years before the monthly snapshots usable, so that 2005 and 2011 are not twice as busy as the years around them.

**How.** A row with `delta = d` has one play at its date `L`, and `d − 1` plays at times that are not known, after the previous snapshot or the date the song was added, whichever is later. The `d − 1` are spread evenly over those days, as fractions of a play (weights that add up to `d`). If `L` is not after that start, which happens when Music resets a count or syncs one late, the whole row stays at `L`.

Listening is not even, so this is not exact, and it was measured. The plays since 2022, which are nearly all dated, were made coarse again with the snapshots 30 days to 4 years apart, and each method was compared with the true plays. The numbers are the distance from the true plays as a share of all the plays, per year, for the whole library and for one artist (the top 50):

| Gap between snapshots | Dated at the last play (now) | Spread evenly over the gap | Spread as above |
|---|---|---|---|
| 1 year | 9.9% / 19.9% | 8.9% / 23.7% | 1.8% / 8.3% |
| 2 years | 39.5% / 54.0% | 20.0% / 39.8% | 6.8% / 19.3% |
| 4 years | 75.1% / 98.8% | 22.9% / 47.5% | 15.7% / 33.3% |

Each cell is the whole library, then one artist. For gaps of up to three months, the date of the last play is already within 2% (0.7% for the library and 1.5% for one artist at three months).

- **One artist, album or song is about twice as uncertain** as the library, so its error is shown with it.
- **The date added matters.** Without it the 2 year error for the library is 11.9%, not 6.8%.
- **Tried and not used:** a rate fitted by EM was worse with each iteration, since it treats the last play, which is a late one, as a typical one. Weighting the plays toward the date added (a half-life of two years) helps a little. It was tuned on the same plays it was scored on, so it is an option and not the default.
- **The test years are not the early years.** Since 2022 most plays are of songs that have been in the library for years. In 2004 to 2014 most were of new songs, which are played in bursts, so the real error there is probably higher. It is said so wherever the estimate is shown.
- **On the real history** the estimate gives a smooth curve, about 13k plays in 2004, 18k in 2005, 16k in 2006, 8k to 15k from 2007 to 2011, and 5k to 6k from 2012 to 2014.

**Built.** The estimate is in `ListeningHistory`, and By Year and By Month use it when the setting asks for it. What was decided in building it:

- **Where the plays start.** The undated plays of a row are spread evenly over the time from the later of the middle of the day of the snapshot before the row's and the date its song was added, to the time of its dated play (`undatedSpan(at:)`). A snapshot is a day and not a time, so the middle of the day is where the error is least, and the day is the date of the machine that made it, so it is that day in the zone of the policy. The first snapshot has none before it and starts at the date added. A row that has no start, or whose start is not before its dated play (a play before the date added, as in RFC 0005's `playBeforeAdded`, or a count that was reset), puts its undated plays at its dated play. The weights of a row add up to its plays, and a dated play is never moved.
- **Carried plays.** A row that the archive carried from a song that a successor replaced (RFC 0005) has the plays of the whole history of the old song, and not of the time since the snapshot before, so it is not spread. The history marks it (`carried`), which the query finds from `successors`.
- **The date added** is read with the songs (`Song.added`), from the `added` table.
- **The years.** `estimatedYears()` gives the dated plays, the estimated plays and their play time for every year from the earliest year that an undated play starts in, so a year with no dated play can have an estimate.
- **The setting** is `reports.estimatePlays`, in the settings of the app, and it is off to begin with, since it is a model and By Year has the numbers of the archive until a person chooses the estimate. By Year then reads all of the history, whatever the start of the other reports is, shows the dated plays and the estimated plays stacked, with the estimate in stripes so that it is not only a color, and says so in a note, the list, the tooltip and the Markdown. `ListeningHistoryStore` keeps the histories of the last two policies, so that By Year and the other reports can be shown one after another.
- **The backtest** is a test with a seeded history (`ListeningEstimateBacktestTests`): 300 songs, 6 years and about 87,000 plays, steady or in a burst after a song is added, made coarse by snapshots 30 to 1460 days apart. The distance from the true plays of the years, as a share of all the plays, for the estimate and for putting every play at the last one of its row:

| Gap in days | 30 | 300 | 540 | 730 | 1460 |
|---|---|---|---|---|---|
| Steady, estimate | 0.000 | 0.011 | 0.062 | 0.119 | 0.196 |
| Steady, at the last play | 0.015 | 0.230 | 0.665 | 0.953 | 1.334 |
| Burst, estimate | 0.001 | 0.043 | 0.112 | 0.230 | 0.330 |
| Burst, at the last play | 0.015 | 0.232 | 0.662 | 0.952 | 1.334 |

Without the date added the steady estimate at 730 days is 0.334. The tests fail if the estimate is not much closer than the last play, and if it is worse for snapshots a month apart. A burst is worse than a steady rate, as the table above says of new songs.

**By Month.** `estimatedMonthsByYear(now:)` spreads the undated plays over the months of their span, by the seconds of each month in the time zone of the policy (so a month with a change to daylight saving has its own hours), with the same spans and the same rows with no span as `estimatedYears()`. Both use one `EstimateBuckets`, and a test checks that the months of each year add up to the dated plays and the estimate of that year. A span can start in an earlier year, so with the setting on By Month reads all of the history, as By Year does, and lists every year with a play, dated or estimated. The bars are the dated plays with the estimate on top in stripes, `undated` is 0 (those plays are in the months), and the tooltip, VoiceOver, caption and Markdown give the dated and estimated plays. The setting is shared with By Year. The backtest scores the months as it does the years, as the distance from the true plays of each month as a share of all the plays:

| Gap in days | 30 | 300 | 540 | 730 | 1460 |
|---|---|---|---|---|---|
| Steady, estimate | 0.005 | 0.065 | 0.102 | 0.124 | 0.204 |
| Steady, at the last play | 0.046 | 1.602 | 1.746 | 1.792 | 1.871 |
| Burst, estimate | 0.008 | 0.166 | 0.222 | 0.242 | 0.330 |
| Burst, at the last play | 0.048 | 1.562 | 1.687 | 1.731 | 1.870 |

The synthetic plays have no season, so these say how well the weights place plays, and not whether a real seasonal shape survives. An even spread cancels a season inside a span, so where snapshots are months or years apart the months are the model and the seasons are flattened. The window says so in its note and in the Markdown, and a month in a gap (the years with one snapshot in 2011 and 2014 on the author's archive) is not a measure. Not built: a flag on the years whose snapshots are too far apart for the months to mean anything.

Not built: the estimate in the days, the half-life option, and the error of one artist, album or song, which is about twice that of the library.

**What the estimate does to a long gap.** On the author's archive the snapshots are monthly to October 2007, then there is one in August 2011 and one in December 2014. The snapshot of 2011 found about 36,000 undated plays, and the archive dates 22,000 of them in 2011. The estimate spreads each song's plays over its own span, so a song that is added during the gap has plays only after it was added. About 1,900 songs were added from 2008 to 2010, with 14,000 of the undated plays, which are more per song than the songs of 2003 to 2007 have (6 to 9 against 4). So the years of the gap are not flat: the songs from before the gap give about the same each year, and the new songs add more and more. That is what the dates added say, given a steady rate for each song. A total that is flat across the gap, or a song that is played mostly just after it is added, would give another shape. Both are later options, scored by the same backtest: a flat total per month across a gap (the rows are rebalanced to fit it), and weights toward the date added (the half-life option).

`ListeningHistory` gets the estimated plays, the policy that chooses them, and the setting in the window. The plays per year of RFC 0007 can use them, with the dated plays shown beside. A fit of counts by day (Step 4) uses random draws of the unknown times (it guesses them many times over and fits each guess, which also gives a range) and not the weights, since a play that is 0.03 of a play on each of 700 days would make every one of those days look like a listen. A rate over a window of 30 days or more (Step 3) can use the weights, as fractions of a play: since 2015 the snapshots are a month apart or closer, where the estimate is within about 0.5%. The backtest is a test with a seeded synthetic history, and a script run by hand on a real archive.

### Step 3: rising and falling

**Goal.** Show what is being listened to more and less than before, without being fooled by small numbers: a song that goes from 2 plays to 4 is not news, and one that goes from 200 to 400 is. A rise also means nothing if the whole library is being played more, so a thing's rate is its share of all the plays. The plan was agreed by a statistician, a designer and an architect, and is kept in issue #1078.

**How.**
- **The unit** is an artist or an album. Songs are left out, since most have too few plays for the prior to say anything.
- **The windows** are the last N complete days and the N days before, N being 30, 90 or 180. Both end at the start of a day that the caller gives (`ending`, today when there is none), and no later than the start of today in the time zone of the policy, so neither has a day that is not over, or at the end of the day of the last snapshot when that is earlier, since no play after it is known and the days after it would look like a fall in everything. A window before that starts before the start of the history (the start of the policy, or the first play when it is all of the history) is cut, and the result says so (`isTruncated`) and has no changes, since the plays it is missing would look like a rise in everything.
- **The plays of a window** are an item's dated plays in it and its undated plays spread over the time they were played in (Step 2), as far as that falls in the window, as fractions of a play. An item's rate is its share of the library's plays in the window, so playing more music overall does not make everything rise.
- **Shrinkage.** A Gamma prior on the share, fitted by the method of moments on the window before, over the items with a play in either window: with `x` the plays of an item and `n` those of the library, `m = Σx / (K·n)`, `s²` the sample variance of `x / n`, `v = s² − m/n` (the Poisson noise taken out), and the prior is `Gamma(m²/v, m/v)`. When `v ≤ 0` the items differ no more than chance would make them, and the shape is 1000. Fitting only on the items with a play makes the prior a little narrower than one over every item, so it pulls a little harder, which is on the safe side for "rising".
- **The range.** The share of each window is `Gamma(α + x, β + n)`, so `b₁λ₁ / (b₁λ₁ + b₀λ₀)` is `Beta(a₁, a₀)`, with `a = α + x` and `b = β + n`, and a quantile `q` of it is the ratio `(b₀/b₁) · q/(1 − q)`. The range is from the 0.5% quantile to the 99.5%: a 99% range, which is exact. The ratio shown is the median. The normal on the log of the ratio, from ψ and ψ′, was tried first, and at 99% it is up to 0.23 from the exact range on the log scale with a few plays, on the side that calls a change.
- **The baseline** is the N days just before, or the same N days a year earlier (`ChangeBaseline`), which compares the listening lately with a year ago. A year earlier, the plays between the two windows are left out, the year is a calendar year in the time zone of the policy, and the snapshots that the earlier window falls between must be no more than 35 days apart (`yearEarlierSnapshotGap`), or it must not start before the first snapshot: past that, the plays that have no time are spread too thinly to compare, and the result says so (`isSparse`) and has no changes. On the author's archive that leaves out the windows a year earlier that overlap the gap of November and December 2021, and anything before February 2015.
- **Runs of plays.** Plays come in runs: an album played through, or an artist played all evening, so they are not independent, and the ranges of the Poisson model are too narrow. The dispersion factor `φ` is the Pearson χ² over the degrees of freedom of the dated plays of each item on each day of the windows, against each item's share of each day's plays (`χ² = Σ o²/e − n` over the cells with plays), and at least 1. The plays and the library's plays are divided by `φ` before the fit and the ratio, which widens every range by about `√φ`.
- **Rising and falling.** An item is rising when even the low end of its range is above 1, ranked by that end, and falling when even the high end is below 1, ranked by that end. The ones in between are counted, so the report can say how many might have changed but have too few plays to be sure. The wording says "a 99% range", not "99% sure".
- **Dropped.** The Benjamini–Hochberg correction, the Mann–Kendall test and its seasonal form, STL and "the same number of observed days". Plays are missing per snapshot gap, not per day, and the shares already cancel how much was listened to. Mann–Kendall's p-values are too small for months that follow each other. There are too few monthly points for STL, and the seasons are flattened inside the gaps.

**Built.** `ListeningHistory.risingAndFalling(by:days:against:ending:now:)` gives a `RisingAndFalling`: the two windows, the plays of the library in each, the share that is estimated, the prior, and the rising and falling `ItemChange`s (the plays before and lately, the ratio and its range). The statistics are internal, in `Statistics/` (the incomplete beta function by its continued fraction and its inverse by bisection, the fit and the ratio, and ψ and ψ′ by the recurrence and the asymptotic series for the long run), and are tested against scipy and numpy. The exact quantiles are only worked out when the normal range on the log of the ratio has 1 near or outside it (by less than `min(0.5, 1/min(a))` on the log scale); a range with 1 well inside is no change either way, so a library of 20,000 albums takes a fraction of a second.

**The calibration.** A seeded history of 60 artists in which nothing changes, made coarse by snapshots 30 days apart as in the Step 2 backtest, has its windows ended on many days. The share of the artists that are called rising or falling:

| Window in days | 30 | 90 |
|---|---|---|
| 90% range | 1% to 3% | 6% to 8% |
| 95% range | 0.1% | 3% |
| 99% range (built) | 0% to 0.1% | 0.4% to 0.5% |

A range calls at most its tails by chance, and it does. The artists differ a lot, so the prior is wide and pulls a ratio in little: it is the range, and not the prior, that keeps false calls down. With hundreds of artists a 90% range would list tens by chance, so the range is 99%, which lists a few and misses small changes. The test fails a range that calls 1% or more, and a planted artist played three times as often is the first rising.

**The check on a real archive.** The seeded history plays independently, and a real one does not. On the author's archive, the days of the two windows were shuffled between them many times, which keeps the runs and takes away any change, and the share that was called was counted. Without the dispersion factor it was 46% to 71%; with it (`φ` is 7 to 9 there):

| Window in days | Artists | Albums |
|---|---|---|
| 30 | 0.5% | 0% |
| 90 | 0.8% | 0.03% |
| 180 | 1.7% | 0.1% |

Against a year earlier, with the days of the two windows shuffled between them in the same way, from 2015:

| Window in days | Artists | Albums |
|---|---|---|
| 30 | 0.2% | 0.03% |
| 90 | 0.7% | 0.06% |
| 180 | 1.8% | 0.1% |

Both are within the 2% at which the report would have to stop saying that a range holds the change 99 times in 100. The longer windows call more, since `φ` is one number for all the items, and counting the days that an item was played on, and not its plays, called almost none, at the cost of the small changes. On the real windows, the 90 days call a few artists and no album, and the 180 days about ten artists and a few albums.

**The report (built).** Changes is a report of the window, with pickers for artists or albums, the days (30, 90 or 180, 90 to begin with) how many of each list (10, 20 or 40), what lately is compared with (The Days Before or A Year Earlier), and where the windows end (Today, or the end of a year that is over and has dated plays, newest first), kept per window, and the start of the history of the settings. A year ends the windows at January 1 of the next, so they are its last days; the API takes any day, and the report offers years. Changing the number does not work the changes out again. The undated plays are always spread in, whatever the setting of By Year. The title names both windows. Each list, Played More and Played Less, has a row for each item with its place, its name (and the artist of an album), its plays before and lately (rounded, and "<1" for a fraction of a play), and a bar on a log scale from ⅛× to 8× with a rule at 1×, the range as the bar, the median as a dot and an arrow where the range goes past an end. The words are in the help of the bar, in VoiceOver (one element for each row, with the bar hidden) and in the Markdown: "At least 1.4× as much, likely about 2.1× (99% range 1.4× to 3.5×)" for a rise, and "At most 60% as much, likely about 40% (99% range 20% to 60%)" for a fall. At the accessibility text sizes the bar is under the name. A list that is cut says how many more there are, and an empty list says that nothing was clearly played more or less. The notes say that plays are compared as a share of all the listening, that few plays count as typical, how many more might have changed with too few plays to be sure, that each range holds the real change 99 times in 100 so a few may be listed by chance, and that plays come in runs. When 5% to 25% of the plays are estimated a note says so, and above 25% a warning at the top says that the changes are less sure. A window that is cut says Not Enough History, with fewer days, a later end or an earlier start as the way out, and a year earlier whose snapshots are too far apart says Snapshots Too Far Apart, with another end or the days before as the way out. Copy and Export give the Markdown: a heading, a table for each list and the notes.

**The long run (built).** Changes says what is played more lately; the long run says what has grown or faded steadily over the years. `ListeningHistory.longRun(by:period:alignment:waitMonths:atLeast:ending:now:)` gives a `LongRun` with the complete periods of the history, the growing and fading `ItemTrend`s (the first and last period, the plays, and the change each year with its range), the unsure counts, the items with too few periods and the items played in too few of them.
- **The periods** are the complete years, or half-years, from the start of the history to today (or `ending`), and no later than the last snapshot. Where they lie is a `LongRunAlignment`. By default (`latest`) the last period ends there and the others are laid back from it, so the latest listening is in; with whole periods from January the months since the last January (or July) would be left out. Or they start on the first of a month (`month(m)`), for years from July to July and half-years from March to September and September to March. Each edge is a whole number of periods from one date, so a day that a short month cuts does not move the edges after it.
- **The trend** of an item is the steady change in its share of all the plays of each period that fits its plays best: its plays in a period are Poisson with the mean `exp(log n + a + b·t)`, `n` being the plays of the library, fitted by reweighted least squares (`PoissonTrend`). The plays are counted as in Changes, with the undated plays spread in, and a period with no plays of the item is a 0, so an item that stops being played fades. The change each year is `exp(b)` for a year, or `exp(2b)` for a half-year.
- **The range** is quasi-Poisson at 99%: `b ± t·√φ·se`, with Student's t of `n − 2` degrees of freedom and `φ` the Pearson χ² of the item around its line over its degrees of freedom, since plays vary from period to period far more than chance, as taste does. An item's `φ` from 7 to 23 periods is often too small by chance, so none is less than the tenth percentile of all the judged items' (`φ` is 1 to 5 there on the author's archive, and the median is 5 to 9). Plays with no line that fits best, such as all of them in the last period, are unsure.
- **An item played in few of its periods is not judged.** It needs a play (half a play or more, so that undated plays spread thinly over a gap do not count) in a quarter of its periods (`LongRun.playedShare`), and the report says how many were played in too few. An artist played in the last two half-years of 23, after none for ten years, fits a curve that starts near none and climbs fast, and fits its zeros so closely that its `φ` is near 0 and its range narrow: it was called growing about 700% a year, from 20 plays. It came back, which is a change and not a steady trend. These items also held the floor of `φ` down; without them it rose, from 1 to 2.3 for half-years of artists and from about 2.5 to 5 for albums. The share is fixed and not a setting, since it keeps a model off plays it does not describe rather than being a matter of taste.
- **Tried first, and dropped:** a Theil–Sen slope of each period's expected log share, `ψ(α + x) − ln(β + n)`, with Sen's interval. A period with no plays of an item gives the value of the period's prior, which moves by nearly 1 from year to year, so every quiet item has that noise; and the shrinkage holds it near a floor, so an item that fades sinks to the floor and bounces on it. Measured against the average item played in each period, it called only growth (the number of artists played a year rose from 130 to 481, so the average share fell and steady artists rose against it). On the author's archive it called about 10 artists growing and none fading, whatever the settings.
- **When an item is followed** is a parameter, not a rule: from the first period that starts `waitMonths` after its first song was added (0, 6, 12 or 24 in the report, 12 to begin with), so that an album bought lately does not grow from nothing, and it is judged once it has `atLeast` periods (7, 8, 10 or 12, 7 to begin with; the report offers only the ones that fit in the history). A period with no plays in the library is left out.
- **The report** is Drift, with pickers for artists or albums, Every (Year or 6 Months), Wait After Adding, At Least and Top, kept per window. It is about what you drifted away from and toward, which a rate each year did not say: a first version with a range bar from ½× to 2× a year and "At least 12% more each year" was correct and hard to use. Drifted Away is first, since it is a prompt to play something again, and Drifted Toward is second. The periods are always back from the latest; a picker for where they start was tried and taken out, since the chart of each row shows whether a drift is one odd period, and the start only moved the edges. The colors of Drifted Away and Drifted Toward are parameters of `LongRunView`, orange and blue unless others are given. Each row has its name, how far it drifted on its line, from its first period to its last ("Down to about 35% of the share it had in 2019", "Up to about 4.2× the share it had in 2015", the year being the one the middle of its first period is in), its plays and span, and a small line chart (`ShareSparkline`) of its share of each period with the drift dashed, each on its own scale from none, so it shows the shape. The rate each year and its range are in the help, in VoiceOver and in the Markdown ("about 13% less each year, 99% range 7% to 19% less"). `ItemTrend` carries the share and the line of each period for the chart. Its notes, Markdown and states are otherwise those of Changes. The periods show their days when they do not start on the first of a month ("Dec 19, 2015 – Dec 18, 2026"), and a note says that they are counted back from the latest snapshot. A history with fewer periods than asked says Not Enough History.

**The check of the long run.** On the author's archive, with a year of wait and 7 periods, the order of the periods was shuffled 60 times, the same for every item, which keeps each period's listening and takes away any trend; and the residuals of each item with 20 plays or more were measured for how much one period follows the one before (the lag-1 correlation), which the range takes to be none:

| Every | Items | False calls, shuffled | Residual correlation | Grew | Faded |
|---|---|---|---|---|---|
| Year | Artists | 0.7% | −0.16 | 4 | 5 |
| Year | Albums | 0.7% | +0.23 | 0 | 6 |
| Half-year | Artists | 1.2% | −0.08 | 2 | 15 |
| Half-year | Albums | 1.0% | −0.11 | 2 | 11 |

Without the floor on `φ` the shuffled false calls were 0.6% to 2.4%, and half-years of albums were over 2%; with the median as the floor they were under 0.5% and almost nothing was called. The correlation of short series is measured low by about 1/n, so albums by year are near 0.3. A simulated share that drifts with that persistence and no trend is called 1% to 5% of the time over 11 years, the more the more it is played, so the notes say that a run of years that drifts one way can look like a trend. In a seeded history with no trend the test calls under 2%, and an artist played 1.5 times as much each year is the first to grow and the only one. The report takes about a tenth of a second on the author's archive.

With the periods starting elsewhere (back from the latest, or from April, July or October for years, and March or May for half-years) the shuffled false calls were the same, 0.5% to 1.3%. The items called differ more from one start to another than the false calls do: an item near the edge of its range moves across it when the plays of a few months move to the next period, so an item that grows or fades from every start is surer than one that does so from one.

The table is from before items played in few of their periods were left out. With them left out, the shuffled false calls were 0.2% to 0.9% for every start, and from January the calls were 3 and 5 for years of artists, 0 and 6 for albums, 1 and 14 for half-years of artists and 0 and 11 for albums. What it removed were comebacks: artists played in one or two periods lately and in none for years before.

**Later.** Perhaps a classical decomposition of the library total (a 2×12 centred moving average and a mean ratio for each month of the year) as a toggle in By Month.

### Step 4: how likely a day is

**Goal.** For an artist or an album, how likely it is that any given day has a listen, and by how much that depends on the weekday, the month and what was listened to lately.

**How.**
- **The plain chance** is the days with a listen over the days that were observed. A Beta prior (a little built-in doubt) keeps 1 day in 3 from being read as exactly a third, and gives a range, such as "about 5% to 12%".
- **Days are not independent.** Listening comes in runs and has a weekday and season pattern, so the range is made wider than the plain one, by a beta-binomial model or by resampling whole weeks.
- **How much more likely than usual.** A logistic regression, which is a formula that turns the weekday, the month and the plays of the last weeks into a probability. It has a small penalty so that a weekday that was never listened to does not give an impossible answer.
- **A grid** of the chance by month and weekday for an artist.
- Only the years where plays are dated to the second are used.

### Step 5: the life of an album

**Goals.** How fast an album fades after it is added. Which albums fall and do not come back, which persist, and which are gone back to again and again.

**How.**
- **Fading.** The plays of an album each month are modeled as a floor it settles at plus a part that fades away: `b + a·exp(−t/τ)`, where `t` is the time since it was added. The half-life is `τ·ln 2`. The fit tries a range of half-lives and solves for the other two numbers at each, and the albums are fitted together so that one with few plays borrows from the others. When an album has too little history, the answer is "not known" with its range, and not a number. A slower power-law fade is fitted too, and the one that predicts the months that were held back better is shown.
- **Falling and not coming back.** An album counts as quiet after N months with no plays, and the curves are shown for several N, since one N is a choice. The Kaplan–Meier curve is the standard way to draw "how long until" when some albums are still being played and have not finished. An album added before the first snapshot starts at that snapshot and not at zero. A model of what goes with falling off (the first months' plays, the year it was added) is for later.
- **Going back.** An episode is a run of months where an album is played far above its own usual amount, which is its median over the months that are not in an episode. The episodes of an album and the gaps between them sort albums into those that peak and do not return, those that stay, and those that return again and again. A list for each kind, and the time to come back.

### Step 6: sessions

**Goal.** What is played one song after another: the sessions of a day and their length, which albums are played through in order and which are shuffled, what tends to come after what, and the first and last album of a day.

**How.**
- **The gap** is the time from the end of a song (its start plus its duration) to the start of the next.
- **Where a session ends.** The gaps are a mixture of short ones inside a session and long ones between them. A two-group mixture on the logarithm of the gap finds the typical short gap and the typical long one and where they cross, and says how much the two overlap, so the limit is not a guess.
- **What follows what** is a count of how often an artist is followed by each other artist.
- Only the years where plays are dated one by one are used.

### Step 7: the collection, by date added

**Goal.** How the library grew: when music was added, what came in on a date, and whether the listening goes to new music or to old favorites. The data is in "The date added" above, and it needs no estimate. The plan, agreed by a data analyst (checked on a real archive), a UX designer and a Swift architect, is [#1083](https://github.com/bolsinga/itunes_json/issues/1083).

**The idea: a history of additions.** The history of the plays is a value in columns with a row for each row of `plays`: its time, its song, how many plays, and tables of songs, albums and artists. Every analysis of Step 1 is a function of those columns. A history of additions is the same value with a row for each song, at the time it was added, and one play in each. Then the months, the calendar and the day work on it as they are, and the new code is how it is read and what the charts say.

- **The value (built).** `ListeningHistory` has a `measure`, a `ListeningMeasure` (`plays`, the default, or `additions`), so there is one type and one set of tests. A history of additions has one snapshot with no date, which every row is of, so nothing in it is undated or spread: `datedPlays` is the number of songs and `undatedPlays` is 0. `ListeningHistory.Builder(additionsIn:songs:albums:artists:)` and `appendAddition(date:song:)` make one. The play history's `Song.added` stays the song's own date, so the Step 2 estimate does not change. Changes and Drift have no version for additions.
- **The reader (built).** `ArchiveReading.additionsHistory(timeZone:)`, with a default that gives an empty history for a reader that has none, and `ArchiveStore.additionsHistory(timeZone:)`, which reads in one transaction and makes the history off the actor, as `listeningHistory(policy:)` does. Its policy is `ListeningPolicy.all(timeZone:)`: the songs are the same whatever the start of the plays is. `AdditionsHistoryQuery` reads the songs that a successor did not replace, the dates added of each and of every song that it replaced (through the `finalsuccessors` view), and the albums and artists with the same decoding as the plays (`ListeningHistoryNames`). A song gets the earliest of those dates, including its own: an old ID can carry a later date that was reset. The earliest is found in Swift, since text is not compared as dates. A removed song is counted. A song with no date added has no row. The rows are in the order of their dates, and songs added at one time in the order of their IDs.
- **The store (built).** `ListeningHistoryStore.Source` has the measure, so that additions never take the key of the estimate's `.all` history, and its policy for additions is `.all` in the time zone asked for, so the start of the plays does not read them again. `history(_:policy:counts:)` reads them with `additionsHistory(timeZone:)`. Additions have their own entry beside the two of the plays, so neither pushes the other out, with the same sharing of reads, cancellation and failure rules.
- **Years (built).** `yearsAdded()` gives a `YearAdditions` for each year from the first song added to the last, a year with none as 0: its songs, the albums and the artists whose first song was added in it, and the length of its songs. `addedSoFar(now:)` gives an `AdditionsSoFar`: the songs added from January 1 until now, and from January 1 of the year before until the same time of it. The year is in the time zone of the history.
- **The models and views.** A view takes the measure as a parameter, in its `LoadID` and the source it shows, so that a change clears what is shown and the `latest` guard drops a result that is not the last. The wording comes from the measure of the result that is shown, so a read in flight never shows old numbers with new words (`ListeningWording`, whose unit is "Plays" or "Songs"), and notes of undated plays and snapshots are hidden when there are none.

**The report: Added.** One report, **Added**, in the picker of the reports, with a picker **Show: Years | Months | Calendar | On This Date** kept per window, which is hidden while there is only one. `AddedView(history:counts:color:)` and `AddedModel` read the history of additions from the shared store, in the time zone of the settings, and have its own color, green unless another is given. A switch of Played and Added for the whole window was dropped: it would do nothing in Top, Changes and Drift, and hide which data a report shows.

| Show | What it is |
|---|---|
| **Years** (built) | "Songs added each year", a bar for each year with a tooltip, and a list of the years, newest first, each with its albums, new artists (the first song by an artist) and hours of music, such as "1,204 songs, 96 albums, 31 new artists, 3 days, 4 hours of music". Over the chart, "140 songs so far this year; 210 by this date last year". The Markdown has the note and a table of the years. |
| **Calendar** (built) | "Songs added by day, 2004", the days of a year colored by the songs added, in the color of the report, with a picker of the year kept per window. `addedCalendar(of:now:)` gives an `AddedCalendar`: an `AddedDay` for each day with its songs, the albums whose first song was added on it, and whether it is a day added in bulk. The tooltip says "Mar 3", "212 songs added", "3 albums" and "Added in bulk", and VoiceOver reads the day, its songs and albums, and "added in bulk". The notes say how many songs were added on how many days and how many of them in bulk. The Markdown has a table of the months (the days with songs added, the songs, the albums and the busiest day) and a list of the days added in bulk. No day lacks data. The grid of weeks is shared with the calendar of the plays (`CalendarGrid`). |
| **On This Date** | "Added on December 20", a section for each year with the albums and songs added on that date. |
| **Months** | The songs added in each month of a year. |

Over Time, the Grid and To Date have no version for additions: the counts are small and come in bursts, so a rank of them is mostly ties, and "this year so far" says little, so Years says it in a note. Charts count songs, and their notes add albums, new artists and hours. The report never says "plays" or "additions", and has its own color, backed by its title.

**New music or old favorites.** A listening report, and not part of Added, since it is of the plays: a stacked bar each year of the plays of songs added that year, the year before, and older, with a note such as "In 2025, 30% of your plays were of music added that year." It is the first thing that reads both histories.

**Bulk days (built for Years and the Calendar).** A day is added in bulk when it has at least max(100, 2% of the songs already added). On a real archive this marks the first build-out of the library (the import of a collection and a run of CD ripping) and no later shopping day, which a fixed 100 also marked, and a share of the library alone fails on the first day, when the library is empty. `bulkDays()` gives a `BulkDay` (the start of the day in the time zone of the history, and its songs) for each, and each `YearAdditions` has its `bulkSongs` and `bulkDays`. A bar that adds them up has them as a dotted part on top of the others (`DottedFill`), not stripes, which already mean estimated, and a legend under the chart says "Added in bulk (100+ songs in a day, and at least 2% of the library then)". A year that dwarfs the rest is cut (`AddedScale`): the scale is set by the most songs a year added not in bulk, a year of more than 1.5 times that is drawn to 1.1 times it with a break mark across its dotted part and its real number on top, and a note says which years are cut and how many songs they added in bulk, and "probably when the library was first set up" when the first year is one of them. The tooltip, the list and the Markdown (an In Bulk column) have the songs added in bulk. The calendar scales its colors without them, which would make every other day the palest, and draws them in the light fill of the dotted part with a glyph, so that they are not told by color alone, and its legend has the glyph. A cut bar reads its number in VoiceOver, and a bulk day is never only a color.

**Pull requests** ([#1083](https://github.com/bolsinga/itunes_json/issues/1083)).
1. **The history of additions** (built): the measure, the reader, the query and their tests. No chart.
2. **The Added report with Years** (built): the store's measure and entry, the wording, the report and its Show picker, and Years.
3. **Bulk days** (built): the rule, the dotted part, the cut bar and its note.
4. **Calendar** (built), with the bulk mark.
5. **New music or old favorites.**
6. **On This Date.**
7. **Months.**

### Not planned yet

These stay in the document until an earlier step has shown that the data supports them.

- **A forecast** of the plays of the library, of the top artists and albums for next month, and the chance of "will I play this album next month". It is tested by pretending to be at an earlier month, forecasting the next, and repeating that month after month, and it is scored against simple guesses (the same month last year, last month's rate). It is shown only if it wins. A seasonal smoothing method (Holt–Winters) and the Brier score of a chance are the tools.
- **Eras of taste.** A matrix of artists by months, split into a few groups of artists that rise and fall together (non-negative matrix factorization). The number of groups is chosen by how well months that were left out are rebuilt.
- **Discovery and comfort.** The part of the plays of a month that are of albums added in the last year, and the part that are older.
- **Artists that go together.** Artists that are heard in the same month or session more often than chance would give (pointwise mutual information).
- **Change points.** Months where the total listening changes level.

## Testing

- **Values from elsewhere.** Each function of the statistics has tests against values worked out by another program (Python with numpy, or by hand for the small ones), kept as constants with a comment of how they were found. That is also the way a mistake in a continued fraction or a quantile is found. The tolerances are named, and the tests run on Linux as well.
- **Known answers.** A generator makes a listening history from a known model (a decay with a given half-life, an artist with a given chance per day, a given trend) with a seeded generator, and the test checks that the fit gives the number back, within the error it should have, and that it says "not known" when the history is too short.
- **Properties.** The weights of a row add up to its `delta`, a spread play is inside its interval, the dated plays are not moved, the order of the plays does not change a ranking, and a result does not change when the history is given in another order.
- **Backtests.** The estimate and each forecast are scored by taking the dated plays away, as in the table of Step 2, with a seed and a synthetic history in the test target, since the real history is not in the repository. A test compares the score with the plain guess, so a change that loses to it fails. The scores for one artist, album or song are kept as well as those of the whole library.
- **Additions.** Archives that the engine wrote with songs added at known times, a chain of replaced songs whose first date is the old ID's and one whose first is the survivor's own, and a removed song (`AdditionsHistoryTests`). A test that the history of additions gives the same result through the functions of Step 1 as a history of plays with the same rows does, so that a chart of additions is not a second implementation. Fixtures of a bulk day are added with the rule.
- **No sleeping.** Tests of cancellation and progress wait on a gate (`ArchiveEngineTestSupport.swift`), not on `Task.sleep`.
- **Empty states.** An archive with no dated plays, an album with too few plays, and a policy that leaves nothing each have a view and a test.
- **Views.** A `#Preview` for each chart with a fixture, as in RFC 0007. A color is never the only difference (dated or estimated).

Throwaway programs for trying a method are kept out of the repository, and what they found goes into this RFC.

## Plan

1. **Step 1.** First, `ListeningHistory`, the policy and the reader method (done). Then one chart per pull request, for the dated plays since the start of the window (2015 to begin with): plays by month (done), on this date (done), the most listened to over time by year (done) and by month (done), a year by month (done), the year to date (done), the calendar (done).
2. **Step 2**, the estimate, its backtest and its setting, the plays per year and the months that use it (done). The estimate for the days, and the half-life option, are later.
3. **Step 3**: `risingAndFalling` and its statistics (done), the report (done), the baseline a year earlier (done), the long run (done), and perhaps the decomposition (issue #1078). Then **Step 4**, with the statistics it needs.
4. **Step 5**, which needs the curve fit and the Kaplan–Meier estimate.
5. **Step 6**, sessions, which only needs the order of plays.
6. What is not planned yet, if a step shows it is worth it.
7. **Step 7**, the collection by date added, which needs only Step 1 and can go before or beside the steps above, since it has no estimate and no statistics.

RFCs 0006 and 0007 are changed when the reader gets its method and the window its setting.

## Decided

- **The range of a change is 99%** (Step 3). A 90% range listed 6% to 8% of the artists that did not change, by chance, in a 90 day window.
- **The long run keeps 99%** (Step 3), with a quasi-Poisson trend of the plays rather than a Theil–Sen line. Its wait after adding and its fewest periods are settings of the report, where its periods start is a parameter of the API and not of the report, an item played in fewer than a quarter of its periods is not judged, half-years are offered for more points sooner, and by default the periods end with the latest snapshot.
- **Added is one report** (Step 7), with a picker of what it shows, and not a switch of the window. Over Time, the Grid and To Date have no version for additions.
- **The history of additions has all of the history** (Step 7), with no setting: most of a long-lived library can be added before 2015.
- **A bulk day has at least max(100, 2% of the songs already added)** (Step 7).
- **Removed songs are counted** in the history of additions (Step 7), with no switch. A note says how many are no longer in the library.
- **An album added over days counts at its earliest** (Step 7). On a real archive very few span more than a day, and none more than a year.
- **Purchased tracks keep their latest date** (Step 7). On a real archive no re-download put an old song in a recent year.
- **The day** is midnight to midnight to start with. A day that follows the listening is a later refinement (above).
- **Only the dated play of a row is placed** (Step 1). The other plays of the row are counted and not placed until Step 2 estimates them. This is from the measure of the plays that are not dated (The data), where counting them at the last time makes a peak of a month of listening on one day.

## Open questions

- **A rebuilt archive that has the same counts.** The window keeps the history for the policy and the counts of the archive, so an archive that is made again with the same counts, such as after a change of a rule that does not change them, is not noticed until the counts or the policy change. `ArchiveStore` has the identity of the file (it changes when a create renames a new file over the old one), which is private today. Exposing it would make the key exact.
- **The decay of the estimate.** Whether the estimate for the years without snapshots should use the half-life option by default, once it wins on years it was not fitted on.
