//
//  ArchiveReading.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// What a person sees of an archive. Songs that are another copy of a song under a new persistent
/// ID (the `successors` table, RFC 0005) are not counted.
public struct ArchiveCounts: Sendable, Hashable {
  public var artists: Int
  public var songs: Int
  public var albums: Int
  /// How often songs were played.
  public var plays: Int

  public init(artists: Int, songs: Int, albums: Int, plays: Int) {
    self.artists = artists
    self.songs = songs
    self.albums = albums
    self.plays = plays
  }
}

public enum RankingSubject: String, Sendable, CaseIterable, Codable {
  case artist
  case album
  case song
}

/// What a ranking orders by.
public enum RankingMeasure: String, Sendable, CaseIterable, Codable {
  /// How often the songs were played.
  case plays
  /// How long the songs were played: each play counts the song's duration.
  case playTime = "time"
}

public enum PlayPeriod: Sendable, Hashable {
  case allTime
  /// A calendar year in the machine's time zone.
  case year(Int)
}

public struct RankedItem: Sendable, Hashable, Identifiable {
  /// Identity for a list. It is not shown.
  public var id: Int
  public var rank: Int
  /// The artist, album or song name.
  public var title: String
  /// For an album that is not a compilation, and for a song.
  public var artist: String?
  /// For a song.
  public var album: String?
  public var plays: Int
  /// The milliseconds the songs were played: the sum of the duration of every play. It is the
  /// song's current duration times its plays, since the archive keeps one duration per song.
  public var playTime: Int

  public init(
    id: Int, rank: Int, title: String, artist: String? = nil, album: String? = nil, plays: Int,
    playTime: Int = 0
  ) {
    self.id = id
    self.rank = rank
    self.title = title
    self.artist = artist
    self.album = album
    self.plays = plays
    self.playTime = playTime
  }

  /// The play time as hours and minutes, with the seconds left off. For example "1h 2m".
  public func formattedPlayTime(locale: Locale = .current) -> String {
    PlayTime.format(milliseconds: playTime, locale: locale)
  }
}

/// The plays of one calendar year in the machine's time zone, and the snapshots of that year.
public struct YearPlays: Sendable, Hashable, Identifiable {
  public var year: Int
  public var plays: Int
  /// The milliseconds the songs were played, as for `RankedItem.playTime`.
  public var playTime: Int
  /// How many snapshots the archive applied in the year, by the date in their tags. Snapshots are
  /// what the plays are read from, so a year with few has its plays dated by few readings.
  public var snapshots: Int

  public var id: Int { year }

  public init(year: Int, plays: Int, playTime: Int, snapshots: Int = 0) {
    self.year = year
    self.plays = plays
    self.playTime = playTime
    self.snapshots = snapshots
  }

  public func formattedPlayTime(locale: Locale = .current) -> String {
    PlayTime.format(milliseconds: playTime, locale: locale)
  }
}

/// How a play time is shown.
public enum PlayTime {
  /// Hours and minutes, with the seconds left off. For example "1h 2m".
  public static func format(milliseconds: Int, locale: Locale = .current) -> String {
    Duration.milliseconds(milliseconds).formatted(
      .units(
        allowed: [.hours, .minutes], width: .narrow, fractionalPart: .hide(rounded: .towardZero)
      ).locale(locale))
  }
}

/// The questions an archive answers.
public protocol ArchiveReading: Sendable {
  func counts() async throws -> ArchiveCounts
  /// The artists, albums or songs that were played the most, by count or by time, the most first.
  func top(_ subject: RankingSubject, by measure: RankingMeasure, in period: PlayPeriod, limit: Int)
    async throws -> [RankedItem]
  /// The years from the first play to the last, oldest first.
  func playYears() async throws -> [Int]
  /// The plays, play time and snapshots of each year from the first play or snapshot to the last,
  /// oldest first. A year with none is 0.
  func playsPerYear() async throws -> [YearPlays]
  /// The plays that the policy gives, as the columns that the analyses of RFC 0008 read. They are
  /// read in one transaction, so they are one state of the archive.
  func listeningHistory(policy: ListeningPolicy) async throws -> ListeningHistory
  /// The songs of the library at the dates they were added, as a history of
  /// `ListeningMeasure.additions` with a row for each song, for the analyses of RFC 0008, Step 7.
  /// It has all of the history, whatever the start of the plays is, and its days are in
  /// `timeZone`. It is read in one transaction.
  func additionsHistory(timeZone: TimeZone) async throws -> ListeningHistory
  /// Lets go of the file, which a caller does before the file is replaced. A question after this
  /// opens it again.
  func close() async
}

extension ArchiveReading {
  public func close() async {}

  /// No plays, for a reader that has none.
  public func listeningHistory(policy: ListeningPolicy) async throws -> ListeningHistory {
    ListeningHistory(policy: policy)
  }

  /// No songs, for a reader that has none.
  public func additionsHistory(timeZone: TimeZone) async throws -> ListeningHistory {
    ListeningHistory(policy: .all(timeZone: timeZone), measure: .additions)
  }

  /// The most played, by the number of plays.
  public func top(_ subject: RankingSubject, in period: PlayPeriod, limit: Int) async throws
    -> [RankedItem]
  {
    try await top(subject, by: .plays, in: period, limit: limit)
  }
}
