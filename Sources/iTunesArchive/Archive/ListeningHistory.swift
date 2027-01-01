//
//  ListeningHistory.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation

/// The plays of an archive as columns, for the analyses of RFC 0008. It has no SQLite, and a test
/// can make one with a `Builder`. A history of `ListeningMeasure.additions` has a row for each song
/// instead, and nothing in it is undated.
///
/// A row is a row of `plays`: `plays[i]` songs were played, and the last of them at `dates[i]`.
/// That one is dated. The other `plays[i] - 1` are not: they were played after the snapshot before
/// the one that found them, and Music does not say when. A row with `plays[i] == 1` has no
/// undated plays. Rows are in the order of their time, and rows with the same time in the order
/// the archive wrote them.
package struct ListeningHistory: Sendable, Equatable {
  package struct Song: Sendable, Hashable {
    /// The persistent ID of the song.
    package var id: String
    package var name: String
    /// The milliseconds of the song, as the archive keeps one duration for a song.
    package var duration: Int
    /// The index into `ListeningHistory.artists` of the artist of the song. It is not an id of the
    /// archive's tables.
    package var artist: Int
    /// The index into `ListeningHistory.albums` of the album of the song.
    package var album: Int
    /// The date the song was added, which is where the undated plays of its first snapshot start
    /// (RFC 0008, Step 2). nil when the archive has none.
    package var added: Date? = nil
    /// Whether the song is no longer in the library (RFC 0005, `songsgone`). Only a history of
    /// `ListeningMeasure.additions` says so.
    package var gone = false
    /// The disc of the album the song is on, from 1, and its track on that disc, from 1, which put
    /// the songs of an album in order (RFC 0008, Step 6). 0 when the history does not read them.
    package var disc = 0
    package var track = 0
    /// The year of the song, its Year in Music (`songs.year`), which tells the albums played
    /// through of a year's music. 0 when the history does not read it.
    package var year = 0
  }

  package struct Album: Sendable, Hashable {
    package var name: String
    /// The index into `ListeningHistory.artists` of the owner of the album (RFC 0005, "Album
    /// owner").
    var owner: Int
    package var compilation: Bool
    /// The tracks of all of its discs, or 0 when the history does not read them.
    package var trackCount = 0
  }

  package let policy: ListeningPolicy
  /// What a row is.
  package let measure: ListeningMeasure

  /// The time of the dated play of each row.
  package private(set) var dates: [Date] = []
  /// The index into `ListeningHistory.songs` of the song of each row.
  private(set) var songIndices: [Int] = []
  /// How many plays each row has, the dated one and the others.
  package private(set) var plays: [Int] = []
  /// The index into `ListeningHistory.snapshotDates` of the snapshot that found each row.
  private(set) var snapshotIndices: [Int] = []
  /// Whether each row is plays that the archive carried from a song that a successor replaced
  /// (RFC 0005). Its plays are of the whole history of the old song, and not of the time since the
  /// snapshot before, so they are not spread.
  package private(set) var carried: [Bool] = []

  package let songs: [Song]
  package let albums: [Album]
  package let artists: [String]
  /// The days of all the snapshots, oldest first, as the start of the day in UTC, and nil for one
  /// that has no date. The archive keeps the day of a snapshot and not the time of day, and a day
  /// can have more than one snapshot. A row's gap is the days since the snapshot before its own,
  /// which is 0 when both are of one day.
  let snapshotDates: [Date?]
  /// How the plays that have no time are weighted over a span that starts at the date its song was
  /// added: by a half-life from that date, or evenly when nil (RFC 0008, Step 2). Only a test
  /// changes it, to compare the two.
  var undatedHalfLife: TimeInterval? = Self.undatedHalfLife

  /// The half-life of the plays of a song after it is added, three months. A new song is played
  /// most just after it is added. Measured on a real archive, it is closer to the true plays than
  /// an even spread on years it was not fitted on.
  static let undatedHalfLife: TimeInterval = 365.2425 / 4 * 86_400

  /// The number of rows.
  package var count: Int { dates.count }

  /// The plays that have a time: one for each row.
  package var datedPlays: Int { count }

  /// The plays that do not have a time, which are not in any day or month of an analysis of the
  /// dated plays.
  package var undatedPlays: Int { plays.reduce(0) { $0 + $1 - 1 } }

  package init(policy: ListeningPolicy, measure: ListeningMeasure = .plays) {
    self.init(
      policy: policy, measure: measure, songs: [], albums: [], artists: [],
      snapshotDates: measure == .additions ? [nil] : [])
  }

  fileprivate init(
    policy: ListeningPolicy, measure: ListeningMeasure, songs: [Song], albums: [Album],
    artists: [String], snapshotDates: [Date?]
  ) {
    self.policy = policy
    self.measure = measure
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
  func gapDays(at row: Int) -> Int? {
    let index = snapshotIndices[row]
    guard index > 0, let end = snapshotDates[index], let start = snapshotDates[index - 1] else {
      return nil
    }
    return Self.utc.dateComponents([.day], from: start, to: end).day
  }

  /// Makes a history one row at a time. The query uses it, and so can a test with no database.
  struct Builder: Sendable {
    private var history: ListeningHistory

    init(
      policy: ListeningPolicy, measure: ListeningMeasure = .plays, songs: [Song], albums: [Album],
      artists: [String], snapshotDates: [Date?]
    ) {
      history = ListeningHistory(
        policy: policy, measure: measure, songs: songs, albums: albums, artists: artists,
        snapshotDates: snapshotDates)
    }

    /// Makes a history of the songs added: give each song with `appendAddition`. It has one
    /// snapshot with no date, which every row is of, so nothing in it is spread.
    init(
      additionsIn timeZone: TimeZone, songs: [Song], albums: [Album], artists: [String]
    ) {
      self.init(
        policy: .all(timeZone: timeZone), measure: .additions, songs: songs, albums: albums,
        artists: artists, snapshotDates: [nil])
    }

    /// A song added at `date`: one play, which is dated.
    mutating func appendAddition(date: Date, song: Int) {
      append(date: date, song: song, plays: 1, snapshot: 0)
    }

    mutating func append(
      date: Date, song: Int, plays: Int, snapshot: Int, carried: Bool = false
    ) {
      history.dates.append(date)
      history.songIndices.append(song)
      history.plays.append(max(plays, 1))
      history.snapshotIndices.append(snapshot)
      history.carried.append(carried)
    }

    func finish() -> ListeningHistory { history }
  }
}
