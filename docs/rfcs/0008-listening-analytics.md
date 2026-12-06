# RFC 0008: Listening Analytics

Status: Draft (2026-12-05). Nothing is built yet. It depends on RFC 0005 (the archive), RFC 0006 (the `iTunesArchive` API) and RFC 0007 (the window).

## Summary

Look at the plays in the archive the way a time series is looked at, and answer questions the top lists cannot.

- **What is listened to the most over time**, and what is rising and falling.
- **Per year and year to date**, what was listened to, month by month.
- **How likely it is** that a day has a listen to an artist or an album.
- **What was listened to on this date** in every year of the history.
- **The life of an album**: it is played a lot when it is added, and then less. How fast, which albums fall and do not come back, which persist, and which are gone back to again and again.
- **Sessions**: what is played one after the other, and which albums are played through.
- **A prediction** of what will be listened to next, kept only if it beats the obvious guess.

The work is a library API in `iTunesArchive` that works on the plays and gives plain values, and charts for the window in `iTunesUI` (Swift Charts). Commands for `tunes` can use the same API later. No statistics package is added: the small set of methods that is needed is written in Swift, one step at a time, and tested against values worked out elsewhere.

## The data

Everything comes from the tables RFC 0005 writes: `plays` (`itunesid`, `date`, `delta`, `count`, `tag`), `snapshots` (`tag`, `date`), `added` (`itunesid`, `date`), and `songs`, `albums` and `artists` for the names.

### A play has a time

`plays.date` is the `playDateUTC` of the song in a snapshot, a time to the second (`2025-06-10T01:09:08Z`). A row with `delta = 1` is one play at that time. Sorted by time, the rows are the order in which songs were played, and the gap between two plays is about the length of the song before it, with a longer gap between sessions. Almost every row in the recent years has `delta = 1` (97% since 2022).

A row with `delta > 1` is plays that happened between two snapshots, and only the last of them has a date. The archive dates all of them at that last play (RFC 0005). That is exact for one play. For the others it piles the plays up at the end of the gap, and with a 4 year gap between snapshots the plays put in the wrong year are about three quarters of all of them (the tables below). This is why 2005 and 2011 look twice as busy as the years around them.

### Resolution

| Years | Snapshots | A play is known to |
|---|---|---|
| 2004–2005 | none; the first one has all the history before it | the last play of each song |
| 2006–2007 | monthly | the last play of each song each month |
| 2008–2014 | one in 2011 and one in 2014 | the last play of each song in a gap of years |
| 2015–2020 | monthly | the last play of each song each month |
| 2021 on | daily or near it | the time, for nearly every play |

So a day-level or session question has an answer only from 2021, a month-level one from 2015 (and for 2006–2007), and a year-level one from the start, once the plays are spread (below).

### Estimating the plays that are not dated

A row with `delta = d` for a song with the previous snapshot at `A`, the song added at `added`, and the last play at `L` has one play at `L` and `d − 1` plays at times that are not known, in `(max(A, added), L]`. If `L` is not after `max(A, added)`, which can happen when Music resets or edits a count or syncs one late, nothing is spread and all of the row is at `L`. The estimate is to spread the `d − 1` evenly over the days of the interval. A play then has a `weight`, which is 1 for a play that is dated and a fraction of a play for each day of an interval that a play was spread over. The weights of a row add up to `d`.

This is the right answer if the plays of a song were spread evenly over the interval: the last of `d` such plays is at `L`, and the others are then spread evenly before it. Listening is not even, so the estimate has a bias, and it was chosen and measured by a test. The plays since 2022, which are nearly all dated, were made coarse again, with the snapshots 30 days to 4 years apart (five different end dates for each), and each method was scored against what the plays were. The score is the sum of the distances from the true plays, as a part of all the plays.

For the plays of the whole library, per year:

| Gap between snapshots | Dated at the last play (now) | Spread evenly over the gap | Spread over `(max(A, added), L]` |
|---|---|---|---|
| 30 days | 0.1% | 0.7% | 0.1% |
| 1 year | 9.9% | 8.9% | 1.8% |
| 2 years | 39.5% | 20.0% | 6.8% |
| 4 years | 75.1% | 22.9% | 15.7% |

For the plays of one artist (the top 50 artists), per year, and in brackets per month:

| Gap between snapshots | Dated at the last play (now) | Spread evenly over the gap | Spread over `(max(A, added), L]` |
|---|---|---|---|
| 90 days | 1.5% (27%) | 6.0% (91%) | 0.7% (17%) |
| 1 year | 19.9% (67%) | 23.7% (116%) | 8.3% (44%) |
| 2 years | 54.0% (94%) | 39.8% (123%) | 19.3% (66%) |
| 4 years | 98.8% (125%) | 47.5% (127%) | 33.3% (89%) |

- **The error is about twice as large for one artist** as for the library, because a library's errors cancel and an artist's do not. Every use for one artist, album or song is as uncertain as the second table says, and is shown with that error. An analysis of the whole library can use the first.
- **The date added matters.** Without it the 2 year error is 11.9%, and not 6.8%.
- **The spread is smooth, so it cannot say how sure it is.** To get a range, the unknown times can be drawn at random many times and the result given as the middle and the band of the draws (multiple imputation).
- **A rate fitted by EM was worse**, and worse with each iteration, so it is not used. The reason is that it is fitted to the wrong likelihood. The last play `L` is the largest of `d` times and so is later than a typical one, and the fit counted it as if it were one of the times, so it moved the plays later and later. It also had a free rate for each month, and iterating that reaches spikes. A fit that is right would treat each row as censored (the other `d − 1` are before `L`) and keep the rate smooth, and it is not needed unless the spread is not enough.
- **A weight that falls with the time since the add**, with a half-life of two years, lowers the 4 year error for the library to about 10%, and for one artist only from 33% to 31%. It was chosen on the plays it was scored on, so it is an option, and it would be kept only if it wins on years that it was not fitted on.
- **The test is not the history it will be used on.** Since 2022 most of the plays are of songs that have been in the library for years, and in 2004 to 2014 most were of new songs, which are played in bursts. The plays per row in 2005 and 2011 are far higher than in 2022 (5 to 7 against 1.1). The real error there is probably higher than the tables, and it is said so wherever the estimate is shown.

For the years of the history that have no snapshots, the spread gives a smooth curve (about 13k plays a year in 2004, 18k in 2005 and 16k in 2006, about 8k to 15k from 2007 to 2011, and about 5k to 6k from 2012 to 2014) where the dated plays gave 2005 and 2011 twice as busy as the years around them.

### The resolution policy

Every analysis is given a policy, and the window has a setting for it:

- **Since.** The first day that is used. The default is 2015-01-01, where there are monthly snapshots. It can be earlier, which adds the estimated plays and marks them, or later, to use only what is dated.
- **Estimated plays.** A play is `dated` or `estimated`. A chart shows the two apart (a lighter color or a second series, and a mark that is not only a color) and can leave the estimated ones out.
- **The day.** A day is midnight to midnight in a time zone, which is the machine's as in RFC 0007's plays per year. Plays are stored as UTC times, so a day is worked out in Swift from the time with one fixed `Calendar`. A day on a change to daylight saving has 23 or 25 hours, and nothing assumes 24. A later refinement is a listening day that starts with the first song played after a midnight, unless music was playing past midnight the night before, in which case those plays belong to the day before. That needs sessions (Step 6), so it waits for them.

An analysis that counts days (Step 4) or sessions (Step 6) can only be given plays that are dated to the second. The type says so, and it does not take a history with estimated plays.

## The things that are analyzed

- **Song.** A persistent ID (`songs`).
- **Artist.** A song always has an artist, and a play is of the artist of its song.
- **The artist of an album** comes from its songs: if they all have the same artist, that is the artist of the album, and if they do not, the album is a compilation and is encoded as one (the reserved artist of RFC 0005, "Various Artists"). This is a rule of the analysis and is not the owner rule of RFC 0005, which starts from the Album Artist field and the compilation flag.
- **Album.** All the discs of an edition are one album, and each edition is another. The key is the artist of the album (above) and the title without a disc marker (`AlbumNameSuffixes.withoutDiscMarker`, the same rule as the disc name finding in RFC 0005), and not the disc number, the disc count or the track count, which are in the rows of `albums`. "The White Album [Disc 1]" and "[Disc 2]" are one album. "The White Album" and "The White Album (Deluxe)" are two. The album of a song is worked out in Swift once and kept as a column of the history, since the rule is not in SQL.

## The API

All of it is in `iTunesArchive`, and has no SQLite, Charts or SwiftUI in its types.

- **The reader.** `ArchiveReading` (RFC 0006) gets a method that gives the `ListeningHistory` for a policy, so that the window still holds one reader (`any ArchiveReading`) and one test double. `ArchiveStore` implements it with a package `ArchiveQuery` that reads the rows.
- **`ListeningHistory`** is a value in columns: the time of each play as seconds since 1970, the song as an index, the weight as a `Float`, and whether it is dated, with tables of the songs, and the album and artist of each. 200,000 plays in columns are a few megabytes. The query adds each play to the columns as it reads it, and does not make a `Database.Row` for each play, which would take much more.
- **The policy** is a `Sendable` struct that is passed to the call, so the store does not have to know a time zone that is not its own.
- **Analyses** are functions of a `ListeningHistory` that give `Sendable` values: a series of `(date, value)`, a ranking, a table of albums with their fitted numbers, a forecast with its bands. They are tested without a database and build on Linux, and the views draw them and write Markdown from them, as RFC 0007 does.
- **The model.** An `@Observable @MainActor` model, like `TopListModel`, owns the policy and the results. A change of the policy cancels the load that is running, a fit that takes long runs off the main actor and checks for cancellation, and one that has steps reports its progress as `ArchiveProgress` does. A result is kept for the identity of the archive file and the policy, and is dropped when the archive is made again.
- **SQL.** The plays are read once and everything is added up in Swift, since the day has a time zone and the album has a rule that SQL does not have, and a history of 200,000 plays is read in a fraction of a second. A grouped query is used only if a measurement shows a need, and then for dated plays. A view that is added is made by `prepareArchive` and needs no change of the schema version (RFC 0005), but one that is changed has to get a new name, since `CREATE VIEW IF NOT EXISTS` leaves the old one, and a test checks the SQL of every query against the real schema. Window functions need SQLite 3.25, which the `CSQLite` target and the Linux package have to be checked for. The weights of the estimate are not stored in the archive, since a column of them is a change of the schema.

## Statistics that are needed, and written here

There is no package in the Swift ecosystem for this that is kept up, tested and works on Linux, and every dependency in this package is pinned. What is needed is small. Apple's Accelerate has linear algebra and sums, but it does not exist on Linux, so it can only be a later speed-up under `#if canImport(Accelerate)`. swift-numerics has the special functions but not the incomplete ones, regression or fitting. Each function is written in the pull request of the step that needs it, and not before, with a doc comment that says what it is for in plain words and a test against a value worked out by another program.

- **Summaries.** Mean, variance, median, quantile, median absolute deviation, a moving average, an exponentially weighted average.
- **Counts.** The Poisson and negative binomial distributions, and the Gamma and Beta distributions with the regularized incomplete gamma and beta functions and their inverses, for credible intervals. `lgamma` is not thread-safe on Glibc, so `lgamma_r` or a function of our own is used, and it is tested on Linux. The incomplete functions use a series or a continued fraction depending on the argument (Lentz's method with a floor and a limit on the steps), work in logarithms for large counts, and the inverses use Halley's method with bisection as a fallback.
- **Shrinkage.** A negative binomial (Gamma–Poisson) prior fitted by marginal likelihood, one for each kind of thing (artist, album, song), that pulls the rate of something with a few plays toward the rate of its kind.
- **Trend.** The Theil–Sen slope and the Mann–Kendall test with the correction for ties, in its seasonal form, with a block bootstrap for the autocorrelation, and a correction for the number of things tested (Benjamini–Hochberg).
- **Regression.** Logistic and Poisson or negative binomial regression by iteratively reweighted least squares, with a ridge term (a day that is never listened to on a weekday would otherwise give an infinite coefficient) and a small Cholesky solver. They have a handful of columns, so no linear algebra package is needed.
- **Curve fitting.** The decay (below) has a rate that is linear in two of its three numbers, so it is fitted with a grid on the third (`log τ`) and a non-negative fit of the other two for each point of the grid (variable projection). That is steadier on a short history than Levenberg–Marquardt, and says when the likelihood is flat in `τ`.
- **Survival.** The Kaplan–Meier estimate, and later a Cox model by Newton's method on the partial likelihood.
- **Forecasts.** A seasonal naive forecast, Holt–Winters smoothing, and a rolling-origin backtest with the usual scores (absolute error, Brier score, log loss, a skill score against the baseline, calibration).
- **Factoring.** Non-negative matrix factorization by multiplicative updates, and pointwise mutual information.
- **Random numbers.** A seeded generator (SplitMix64) for the bootstrap, the draws of the estimate, simulation and repeatable tests.

## The analyses

Each is a step with its own pull request, or more than one. A step gives a function of a `ListeningHistory`, a model for the window, a chart, and tests. A step is kept only if it gives something that is true: a fit or a forecast is scored on plays that were held back, and is compared with the plain guess.

### Step 1: looking, with the dated plays

The first charts need no estimate and no statistics, so they come first, for the plays since the default date (2015), with the history read once as above.

- **The most listened to over time.** A bump chart of the rank of the top artists or albums by year or month (a `LineMark` and a `PointMark` with the axis turned over), a stacked area of the top N, and a ranking for a range that can be moved. The series are limited to the top N and a year at a time, so that a chart has some thousands of marks at most.
- **A year and the year to date, by month.** A grid of months by artist or album (`RectMark`), for a year, and for the days of the year so far against the same days of other years.
- **On this date.** For a day, the artists, albums and songs of that date in every year, from 2021 by the day, and from 2015 by the month around it, with the resolution said.
- **A calendar.** A grid of days colored by plays, with the week and weekday of each day as whole numbers.
- **tvOS** has charts that do not take a touch or a pointer, so it shows them without a selection, or not at all in this step.

### Step 2: the estimate

`ListeningHistory` gets the estimated plays, the policy that chooses them, and the setting in the window. It has the backtest of the tables above as a test with a seeded synthetic history, and a script that is run by hand on a real archive. It is also used by the plays per year of RFC 0007, with the dated plays shown beside the estimate. The estimate is given with the error of the second table, and an analysis that fits counts uses draws of it (multiple imputation) and not the weights, since a count model needs whole plays, and a play that is 0.03 of a play on each of 700 days makes every one of those days look like a listen.

### Step 3: rising and falling

A count that goes up from 2 to 4 is not news, and one that goes from 200 to 400 is. And a rise is nothing if the library is being played more. So the rate of an artist or album is its share of the plays of the library, in the last window against the window before, with the same number of days in both (days that were observed, since a day without a snapshot is not a day without a play). A thing with few plays is pulled toward the share of its kind by the negative binomial prior, and is ranked by the lower end of the range of its change and not by the middle, so that "rising" means that it is clearly rising. For a steady direction over a long time there is the Theil–Sen slope with the seasonal Mann–Kendall test, with the tie correction and the block bootstrap, and the correction for the number of things tested. A decomposition of the total into a trend, a season and what is left (a classical one first, and STL if that is not enough) shows the months of the year that are busy.

### Step 4: how likely a day is

The chance that a day has a listen to an artist or an album is the days that did, over the days that were observed and could have, with a Beta prior so that 1 day in 3 is not a third. The days of one listener are not alike (a weekday, a season, runs of days), so the range is made with an overdispersed (beta-binomial) model or a bootstrap of whole weeks, and is wider than a plain binomial one. With a logistic regression on the day of the week, the month, and the plays of the last weeks (taking care that a backtest does not use a week it is predicting), how much more likely than usual. A grid of the chance by month and weekday for an artist. Only days from the years where plays are dated to the second are used.

### Step 5: the life of an album

- **Decay.** The monthly plays of an album are modeled as a negative binomial with a mean of the library's plays that month times `b + a·exp(−t/τ)`, where `t` is the time since it was added. The library's plays are the exposure, so that an album does not seem to fade because the library was played less. `b` is the floor it settles at, and the half-life is `τ·ln 2`. It is fitted for each album with enough plays by the grid on `log τ` above, with priors on `log τ` and `log b` that are the ones of all the albums (a hierarchical fit by shrinkage). With a short history `τ` and `b` are not identified (an album that has not settled has no floor), and then the answer is "not known" with the range of the profile, and not a number. A power law `b + a·(1 + t/c)^(−p)` is fitted too, and the one that predicts the held-back months better is shown, since listening often fades slower than an exponential.
- **Falling and not coming back.** The event is "no plays for N months", and the curves are shown for several N, since one N is a choice. The clock is the time since the last play, and an album can have the event again (gap times). An album that was added before the first snapshot is left-truncated: it enters at the first snapshot, not at zero. The Kaplan–Meier curve shows how long albums last. A Cox model, later, says what goes with it (the plays in the first months, the year it was added, with covariates that change with time and errors grouped by artist).
- **Going back.** A listening episode is a run of months where the rate of an album is well above its usual one, which is the median of the months that are not in an episode (so that an episode does not raise its own bar), by a number of absolute deviations. The episodes of an album and the gaps between them make three kinds: those that peak and do not come back, those that stay, and those that come back again and again (more than a number of episodes after a long gap). A list for each kind, and the time to come back.

### Step 6: sessions

The order of plays gives sessions, from the years where plays are dated one by one. A gap is the time from the end of a song (its start plus its duration) to the start of the next, and the gaps are a mixture of short ones inside a session and long ones between them. A mixture of two components on the logarithm of the gap gives the limit and says how much the two overlap, instead of a limit that is guessed.

Out of that: the sessions of a day and their length, which albums are played through in order and which are played shuffled, what comes after what (a chain of artists, with the chance that an artist is followed by another), and the first and last album of the day.

### Not planned yet

These stay in the document until an earlier step has shown that the data supports them.

- **A forecast** of the plays of the library and of the top artists and albums for the next month, and a chance for "will I play this album next month". It is tested by taking the data to a month, forecasting the next, and moving the month forward (a rolling origin), with a skill score against the same month last year and against last month's rate, and a table of calibration. It is shown only for a forecast that wins, and its bands come from the errors of the backtest.
- **Eras of taste.** A matrix of artists by months, factored into a few parts that are each a group of artists and when it was heard. The number of parts is chosen by how well the months that were left out are rebuilt, and by whether the parts are the same for other starts.
- **Discovery and comfort.** The part of the plays of a month that are of albums added in the last year, and the part that are older.
- **Artists that go together.** Pointwise mutual information of artists in the same month, or the same session.
- **Change points.** Months where the total listening changes level.

## Testing

- **Values from elsewhere.** Each function of the statistics has tests against values worked out by another program (Python with numpy, or by hand for the small ones), kept as constants with a comment of how they were found. That is also the way a mistake in a continued fraction or a quantile is found. The tolerances are named, and the tests run on Linux as well.
- **Known answers.** A generator makes a listening history from a known model (a decay with a given half-life, an artist with a given chance per day, a given trend) with a seeded generator, and the test checks that the fit gives the number back, within the error it should have, and that it says "not known" when the history is too short.
- **Properties.** The weights of a row add up to its `delta`, a spread play is inside its interval, the dated plays are not moved, the order of the plays does not change a ranking, and a result does not change when the history is given in another order.
- **Backtests.** The estimate and each forecast are scored by taking the dated plays away, as in the tables above, with a seed and a synthetic history in the test target, since the real history is not in the repository. A test compares the score with the plain guess, so a change that loses to it fails. The scores for one artist, album or song are kept as well as those of the whole library.
- **No sleeping.** Tests of cancellation and progress wait on a gate (`ArchiveEngineTestSupport.swift`), not on `Task.sleep`.
- **Empty states.** An archive with no dated plays, an album with too few plays, and a policy that leaves nothing each have a view and a test.
- **Views.** A `#Preview` for each chart with a fixture, as in RFC 0007. A color is never the only difference (dated or estimated).

Throwaway programs for trying a method are kept out of the repository, and what they found goes into this RFC.

## Plan

1. **Step 1**, one chart per pull request, for the dated plays since 2015: the most listened to over time, a year and the year to date, on this date, the calendar. This comes with `ListeningHistory`, the reader method and the policy with its setting in the window.
2. **Step 2**, the estimate, its backtest and its setting, and the plays per year that use it.
3. **Steps 3 and 4**, each with the statistics it needs.
4. **Step 5**, which needs the curve fit and the Kaplan–Meier estimate.
5. **Step 6**, sessions, which only needs the order of plays.
6. What is not planned yet, if a step shows it is worth it.

RFCs 0006 and 0007 are changed when the reader gets its method and the window its setting.

## Decided

- **The day** is midnight to midnight to start with. A day that follows the listening is a later refinement (above).
- **The artist of an album** is the artist of its songs, and an album that has more than one is a compilation (above).
- **Editions** are different albums: "Deluxe" and "Remastered" are not joined with the album they are of.

## Open questions

- **Guest artists.** An album by one artist can have a song with a guest in its artist ("A feat. B"), and by the rule above it would be called a compilation. Whether the Album Artist field, when it is set, should win, or the guests should be taken off the artist first. Not urgent: the first thing to do is to look in the data for how many albums have this, and if it is hardly noticeable it stays as it is.
- **The decay of the estimate.** Whether the estimate for the years without snapshots should use the half-life option by default, once it wins on years it was not fitted on.
