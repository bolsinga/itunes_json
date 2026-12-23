//
//  SessionsTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/22/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// January 2, 2022.
private let firstDay = Date(timeIntervalSince1970: 1_641_081_600)

@MainActor
struct SessionsModelTests {
  private let first = ListeningPolicy(timeZone: .gmt, sinceYear: 2015)
  private let second = ListeningPolicy(timeZone: .gmt, sinceYear: 2016)
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// Daily snapshots through March 2022, and a session of 6 songs each morning and evening.
  private func history(_ policy: ListeningPolicy) -> ListeningHistory {
    let snapshots = (-1..<89).map { firstDay.addingTimeInterval(Double($0) * 86_400) }
    var builder = ListeningHistory.Builder(
      policy: policy,
      songs: [ListeningHistory.Song(id: "0", name: "S", duration: 200_000, artist: 0, album: 0)],
      albums: [ListeningHistory.Album(name: "A", owner: 0, compilation: false)],
      artists: ["Artist"], snapshotDates: snapshots)
    for day in 0..<60 {
      for hour in [9, 21] {
        for song in 0..<6 {
          // Gaps of 3 to 33 seconds inside a session.
          let offset = Double(song) * 200 + Double(song * (3 + (day + song) % 31))
          builder.append(
            date: firstDay.addingTimeInterval(
              Double(day) * 86_400 + Double(hour) * 3_600 + Double(day % 7) * 300 + offset),
            song: 0, plays: 1, snapshot: snapshots.count - 1)
        }
      }
    }
    return builder.finish()
  }

  private func reader() async -> StubReader {
    let reader = StubReader()
    await reader.set(history(first), for: first)
    return reader
  }

  @Test func showsTheSessionsOfTheDaysWithTimes() async throws {
    let model = SessionsModel(store: ListeningHistoryStore(reader: await reader()))
    await model.load(policy: first, counts: nil, now: now)
    let sessions = try #require(model.sessions)
    #expect(sessions.fit != nil)
    #expect(sessions.sessions == 120 && sessions.medianSongs == 6)
    #expect(sessions.longest.first?.artist == "Artist")
    #expect(model.failure == nil)
  }

  @Test func theSessionsOfAnotherPolicyAreNotShownWhileItIsRead() async throws {
    let reader = await reader()
    let model = SessionsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    let gate = Gate()
    await reader.hold(second, at: gate)
    let load = Task { await model.load(policy: second, counts: nil, now: now) }
    await gate.waitForArrival()
    #expect(model.sessions == nil)
    await gate.open()
    await load.value
  }

  @Test func aFailureIsShown() async throws {
    let reader = StubReader()
    await reader.fail(with: DatabaseError.cannotPrepare("no"))
    let model = SessionsModel(store: ListeningHistoryStore(reader: reader))
    await model.load(policy: first, counts: nil, now: now)
    #expect(model.failure != nil && model.sessions == nil)
  }
}

private func sessions(undatedShare: Double = 0) -> ListeningSessions {
  // Gaps of about 10 seconds inside a session and 14 hours between, crossing at 25 minutes.
  let fit = SessionGapFit(
    insideMean: log(10), insideDeviation: 1, insideWeight: 0.9, betweenMean: log(14 * 3_600),
    betweenDeviation: 1.5, crossing: log(25 * 60), overlap: 0.012)
  let start = firstDay.addingTimeInterval(19 * 3_600 + 14 * 60)
  return ListeningSessions(
    window: DateInterval(start: firstDay, end: firstDay.addingTimeInterval(89 * 86_400)),
    days: 89, daysPlayed: 70, gaps: 2_000, fit: fit,
    bins: [.init(lower: 0, upper: 0.5, count: 3)], sessions: 150, medianLength: 48 * 60,
    medianSongs: 11,
    lengths: [
      .init(upTo: 15 * 60, sessions: 30), .init(upTo: 30 * 60, sessions: 30),
      .init(upTo: 60 * 60, sessions: 45), .init(upTo: 120 * 60, sessions: 30),
      .init(upTo: 240 * 60, sessions: 12), .init(upTo: nil, sessions: 3),
    ],
    longest: [
      ListeningSession(
        start: start, end: start.addingTimeInterval(3 * 3_600 + 12 * 60), songs: 48,
        artist: "Artist"),
      ListeningSession(start: start, end: start.addingTimeInterval(2 * 3_600), songs: 1),
    ], undatedShare: undatedShare)
}

struct SessionsWordingTests {
  private let locale = Locale(identifier: "en_US")

  @Test func lengthsAreInAtMostTwoUnits() {
    #expect(SessionsWording.length(45, locale: locale) == "45 sec")
    #expect(SessionsWording.length(25 * 60, locale: locale) == "25 min")
    #expect(SessionsWording.length(3 * 3_600 + 12 * 60 + 5, locale: locale) == "3 hr, 12 min")
  }

  @Test func theTitleAndWhyThereAreNoSessions() {
    #expect(
      SessionsWording.title(of: sessions(), timeZone: .gmt, locale: locale)
        == "Sessions, Jan 2\u{2009}–\u{2009}Mar 31, 2022")
    #expect(
      SessionsWording.title(of: ListeningSessions(window: nil), timeZone: .gmt, locale: locale)
        == "Sessions")
    #expect(
      SessionsWording.tooFewGaps(1, locale: locale)
        == "These days have only 1 gap between songs, too few to find where a session ends.")
    #expect(
      SessionsWording.tooFewGaps(40, locale: locale)
        == "These days have only 40 gaps between songs, too few to find where a session ends.")
    #expect(SessionsWording.noDays(locale: locale).contains("too far apart"))
    #expect(
      SessionsWording.notes(for: sessions(), locale: locale)[0].contains(
        "more than 7 days apart and more than 25% of the plays between them had no time"))
  }

  @Test func theSummariesSayWhereASessionEnds() {
    let lines = SessionsWording.summaries(of: sessions(), locale: locale)
    #expect(
      lines == [
        "A gap of more than 25 min between songs ends a session.",
        "Inside a session the typical gap between songs is 10 sec, and between sessions it is 14 hr.",
        "By the two curves, about 1.2% of the gaps fall on the wrong side of the limit.",
        "150 sessions on 70 of 89 days.",
        "Half of the sessions last 48 min or less, and half have 11 songs or fewer.",
      ])
    #expect(SessionsWording.summaries(of: ListeningSessions(window: nil), locale: locale).isEmpty)
  }

  @Test func oneSessionIsNotPlural() {
    var one = sessions()
    one.sessions = 1
    one.daysPlayed = 1
    #expect(SessionsWording.summaries(of: one, locale: locale)[3] == "1 session on 1 of 89 days.")
  }

  @Test func theTableOfLengthsAndTheLongest() {
    let all = sessions()
    #expect(SessionsWording.name(of: all.lengths[0], locale: locale) == "Up to 15 min")
    #expect(SessionsWording.name(of: all.lengths[5], locale: locale) == "More than 4 hr")
    #expect(SessionsWording.share(of: all.lengths[2], in: all, locale: locale) == "30%")
    #expect(
      SessionsWording.about(all.longest[0], timeZone: .gmt, locale: locale)
        == "Jan 2, 2022 at 7:14\u{202F}PM: 3 hr, 12 min, 48 songs, mostly Artist")
    #expect(
      SessionsWording.about(all.longest[1], timeZone: .gmt, locale: locale)
        == "Jan 2, 2022 at 7:14\u{202F}PM: 2 hr, 1 song")
  }

  @Test func theNotesAndTheWarning() {
    #expect(SessionsWording.notes(for: sessions(), locale: locale).count == 3)
    let some = SessionsWording.notes(for: sessions(undatedShare: 0.1), locale: locale)
    #expect(some.count == 5)
    #expect(some.contains { $0.hasPrefix("10% of the plays of these days have no time") })
    #expect(SessionsWording.warning(for: sessions(undatedShare: 0.1), locale: locale) == nil)
    #expect(SessionsWording.warning(for: sessions(undatedShare: 0.3), locale: locale) != nil)
  }
}

struct SessionsMarkdownTests {
  @Test func theSummariesTheTablesAndTheNotes() {
    let markdown = SessionsMarkdown(timeZone: .gmt, locale: Locale(identifier: "en_US"))
      .format(sessions())
    let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    #expect(lines.first == "# Sessions, Jan 2\u{2009}–\u{2009}Mar 31, 2022")
    #expect(lines.contains("- A gap of more than 25 min between songs ends a session."))
    #expect(
      lines.contains { $0.contains("Length") && $0.contains("Sessions") && $0.contains("Share") })
    #expect(lines.contains { $0.contains("Up to 1 hr") && $0.contains("45") && $0.contains("30%") })
    #expect(lines.contains("## The Longest Sessions"))
    #expect(lines.contains { $0.hasPrefix("1. Jan 2, 2022") && $0.hasSuffix("mostly Artist") })
    #expect(lines.last?.hasPrefix("- ") == true)
  }
}
