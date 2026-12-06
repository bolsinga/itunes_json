//
//  ListeningHistory.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// The plays of an archive as columns, for the analyses of RFC 0008. It has no SQLite, and a test
/// can make one with a `Builder`.
///
/// A row is a row of `plays`: `plays[i]` songs were played, and the last of them at `dates[i]`.
/// That one is dated. The other `plays[i] - 1` are not: they were played after the snapshot before
/// the one that found them, and Music does not say when. A row with `plays[i] == 1` has no
/// undated plays. Rows are in the order of their time, and rows with the same time in the order
/// the archive wrote them.
public struct ListeningHistory: Sendable, Equatable {
  public struct Song: Sendable, Hashable {
    /// The persistent ID of the song.
    public var id: String
    public var name: String
    /// The milliseconds of the song, as the archive keeps one duration for a song.
    public var duration: Int
    /// The index into `ListeningHistory.artists` of the artist of the song. It is not an id of the
    /// archive's tables.
    public var artist: Int
    /// The index into `ListeningHistory.albums` of the album of the song.
    public var album: Int
  }

  public struct Album: Sendable, Hashable {
    public var name: String
    /// The index into `ListeningHistory.artists` of the owner of the album (RFC 0005, "Album
    /// owner").
    public var owner: Int
    public var compilation: Bool
  }

  public let policy: ListeningPolicy

  /// The time of the dated play of each row.
  public private(set) var dates: [Date] = []
  /// The index into `ListeningHistory.songs` of the song of each row.
  public private(set) var songIndices: [Int32] = []
  /// How many plays each row has, the dated one and the others.
  public private(set) var plays: [UInt16] = []
  /// The index into `ListeningHistory.snapshotDates` of the snapshot that found each row.
  public private(set) var snapshotIndices: [UInt16] = []
  /// The day of each row in the time zone of the policy, as the number of days since 1970-01-01 of
  /// that zone.
  public private(set) var days: [Int32] = []

  public let songs: [Song]
  public let albums: [Album]
  public let artists: [String]
  /// The dates of all the snapshots, oldest first, and nil for one that has no date. A row's gap
  /// is the time since the snapshot before its own.
  public let snapshotDates: [Date?]
  /// How many rows were left out because their date was not one, or their song was not known.
  public private(set) var skipped: Int

  /// The number of rows.
  public var count: Int { dates.count }

  /// The plays that have a time: one for each row.
  public var datedPlays: Int { count }

  /// The plays that do not have a time, which are not in any day or month of an analysis of the
  /// dated plays.
  public var undatedPlays: Int { plays.reduce(0) { $0 + Int($1) - 1 } }

  public init(policy: ListeningPolicy) {
    self.init(
      policy: policy, songs: [], albums: [], artists: [], snapshotDates: [], skipped: 0)
  }

  fileprivate init(
    policy: ListeningPolicy, songs: [Song], albums: [Album], artists: [String],
    snapshotDates: [Date?], skipped: Int
  ) {
    self.policy = policy
    self.songs = songs
    self.albums = albums
    self.artists = artists
    self.snapshotDates = snapshotDates
    self.skipped = skipped
  }

  /// The days between the snapshot of a row and the one before it, which is how wide the time is
  /// that its undated plays were played in. nil for the first snapshot, and for a snapshot that
  /// has no date or follows one that has none.
  public func gapDays(at row: Int) -> Int? {
    let index = Int(snapshotIndices[row])
    guard index > 0, let end = snapshotDates[index], let start = snapshotDates[index - 1] else {
      return nil
    }
    return Int((end.timeIntervalSince(start) / 86400).rounded())
  }

  /// Makes a history one row at a time, and works out the day of each.
  package struct Builder: Sendable {
    private var history: ListeningHistory
    private let calendar: Calendar
    // The day that the last row was in, so that most rows do not need the calendar. The rows are
    // in order of time, which is what makes that work, and a row outside the day is still right.
    private var dayStart = Date.distantFuture
    private var dayEnd = Date.distantPast
    private var day: Int32 = 0

    package init(
      policy: ListeningPolicy, songs: [Song], albums: [Album], artists: [String],
      snapshotDates: [Date?], skipped: Int = 0
    ) {
      history = ListeningHistory(
        policy: policy, songs: songs, albums: albums, artists: artists,
        snapshotDates: snapshotDates, skipped: skipped)
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = policy.timeZone
      self.calendar = calendar
    }

    package mutating func append(date: Date, song: Int, plays: Int, snapshot: Int) {
      history.dates.append(date)
      history.songIndices.append(Int32(song))
      history.plays.append(UInt16(clamping: max(plays, 1)))
      history.snapshotIndices.append(UInt16(clamping: snapshot))
      history.days.append(dayNumber(of: date))
    }

    /// Counts rows that were left out.
    package mutating func skip(_ count: Int = 1) { history.skipped += count }

    package func finish() -> ListeningHistory { history }

    private mutating func dayNumber(of date: Date) -> Int32 {
      if date < dayStart || date >= dayEnd {
        let start = calendar.startOfDay(for: date)
        dayStart = start
        // A day with a change to daylight saving has 23 or 25 hours.
        dayEnd =
          calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400)
        let local =
          start.timeIntervalSince1970 + Double(history.policy.timeZone.secondsFromGMT(for: start))
        day = Int32(clamping: Int((local / 86400).rounded(.down)))
      }
      return day
    }
  }
}
