//
//  ArchiveReading.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import Foundation

/// What a person sees of an archive. Songs that are another copy of a song under a new persistent
/// ID (the `successors` table, RFC 0005) are not counted.
public struct ArchiveCounts: Sendable, Equatable {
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

  public init(
    id: Int, rank: Int, title: String, artist: String? = nil, album: String? = nil, plays: Int
  ) {
    self.id = id
    self.rank = rank
    self.title = title
    self.artist = artist
    self.album = album
    self.plays = plays
  }
}

/// The questions an archive answers.
public protocol ArchiveReading: Sendable {
  func counts() async throws -> ArchiveCounts
  /// The most played artists, albums or songs, the most played first.
  func top(_ subject: RankingSubject, in period: PlayPeriod, limit: Int) async throws
    -> [RankedItem]
  /// The years from the first play to the last, oldest first.
  func playYears() async throws -> [Int]
}
