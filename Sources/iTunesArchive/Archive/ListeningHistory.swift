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
  public private(set) var songIndices: [Int] = []
  /// How many plays each row has, the dated one and the others.
  public private(set) var plays: [Int] = []
  /// The index into `ListeningHistory.snapshotDates` of the snapshot that found each row.
  public private(set) var snapshotIndices: [Int] = []

  public let songs: [Song]
  public let albums: [Album]
  public let artists: [String]
  /// The days of all the snapshots, oldest first, as the start of the day in UTC, and nil for one
  /// that has no date. The archive keeps the day of a snapshot and not the time of day, and a day
  /// can have more than one snapshot. A row's gap is the days since the snapshot before its own,
  /// which is 0 when both are of one day.
  public let snapshotDates: [Date?]

  /// The number of rows.
  public var count: Int { dates.count }

  /// The plays that have a time: one for each row.
  public var datedPlays: Int { count }

  /// The plays that do not have a time, which are not in any day or month of an analysis of the
  /// dated plays.
  public var undatedPlays: Int { plays.reduce(0) { $0 + $1 - 1 } }

  public init(policy: ListeningPolicy) {
    self.init(
      policy: policy, songs: [], albums: [], artists: [], snapshotDates: [])
  }

  fileprivate init(
    policy: ListeningPolicy, songs: [Song], albums: [Album], artists: [String],
    snapshotDates: [Date?]
  ) {
    self.policy = policy
    self.songs = songs
    self.albums = albums
    self.artists = artists
    self.snapshotDates = snapshotDates
  }

  /// The dates of snapshots are days in UTC.
  private static let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
  }()

  /// The days between the snapshot of a row and the one before it, which is how wide the time is
  /// that its undated plays were played in, to the day. It is 0 for two snapshots of one day. nil for the first snapshot, and for a snapshot that
  /// has no date or follows one that has none.
  public func gapDays(at row: Int) -> Int? {
    let index = snapshotIndices[row]
    guard index > 0, let end = snapshotDates[index], let start = snapshotDates[index - 1] else {
      return nil
    }
    return Self.utc.dateComponents([.day], from: start, to: end).day
  }

  /// Makes a history one row at a time. The query uses it, and so can a test with no database.
  package struct Builder: Sendable {
    private var history: ListeningHistory

    package init(
      policy: ListeningPolicy, songs: [Song], albums: [Album], artists: [String],
      snapshotDates: [Date?]
    ) {
      history = ListeningHistory(
        policy: policy, songs: songs, albums: albums, artists: artists,
        snapshotDates: snapshotDates)
    }

    package mutating func append(date: Date, song: Int, plays: Int, snapshot: Int) {
      history.dates.append(date)
      history.songIndices.append(song)
      history.plays.append(max(plays, 1))
      history.snapshotIndices.append(snapshot)
    }

    package func finish() -> ListeningHistory { history }
  }
}
