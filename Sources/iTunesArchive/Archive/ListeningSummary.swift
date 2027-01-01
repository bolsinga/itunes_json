//
//  ListeningSummary.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Foundation

/// The plays of all time, a year or a month: the totals, the albums played through in order the
/// most times, of all of them and, for a year or a month, of the songs from that year, and the
/// most played artists.
/// `tunes report` and the window's Summary report read it and write it as Markdown.
package struct ListeningSummary: Sendable, Hashable {
  package var totals: PeriodTotals
  /// The days that the albums played through cover.
  package var playedThroughWindow: PlayedThroughWindow
  /// The different albums played through in order in the period.
  package var playedThroughAlbums: Int
  /// The times they were played through in all.
  package var playedThroughTimes: Int
  /// The albums played through in order the most times. `plays` is the times.
  package var albums: [RankedItem]
  /// The most played artists, by the plays of their songs.
  package var artists: [RankedItem]
  /// The albums of the songs from the year of the period played through in order the most times,
  /// or nil for all time.
  package var released: [RankedItem]?

  package init(
    totals: PeriodTotals, playedThroughWindow: PlayedThroughWindow, playedThroughAlbums: Int = 0,
    playedThroughTimes: Int = 0, albums: [RankedItem], artists: [RankedItem],
    released: [RankedItem]?
  ) {
    self.totals = totals
    self.playedThroughWindow = playedThroughWindow
    self.playedThroughAlbums = playedThroughAlbums
    self.playedThroughTimes = playedThroughTimes
    self.albums = albums
    self.artists = artists
    self.released = released
  }

  package var period: PlayPeriod { totals.period }

  /// The year of the songs of `released`, or nil for all time.
  package var releasedYear: Int? {
    switch period {
    case .allTime: nil
    case .year(let year), .month(let year, _): year
    }
  }

  /// Reads the totals and the artists from `reader`, and finds the albums played through in
  /// `order`, the runs of the albums of the history.
  /// - Parameter top: How many albums and artists each ranking has.
  package static func read(
    from reader: any ArchiveReading, period: PlayPeriod, top: Int, order: AlbumOrder,
    timeZone: TimeZone
  ) async throws -> ListeningSummary {
    let totals = try await reader.totals(in: period)
    let artists = try await reader.top(.artist, by: .plays, in: period, released: nil, limit: top)
    var summary = ListeningSummary(
      totals: totals,
      playedThroughWindow: try PlayedThroughWindow(
        order: order, period: period, timeZone: timeZone),
      albums: [], artists: artists, released: nil)
    if summary.releasedYear != nil { summary.released = [] }
    // Only the days whose plays have times have runs, so the others have no albums played through.
    guard case .days = summary.playedThroughWindow else { return summary }
    let played = try order.mostPlayedThrough(in: period, timeZone: timeZone, limit: .max)
    summary.playedThroughAlbums = played.count
    summary.playedThroughTimes = played.map(\.plays).reduce(0, +)
    summary.albums = try order.mostPlayedThrough(in: period, timeZone: timeZone, limit: top)
    if let year = summary.releasedYear {
      summary.released = try order.mostPlayedThrough(
        in: period, timeZone: timeZone, released: year, limit: top)
    }
    return summary
  }

  /// The heading, the totals as a list, and a table for each ranking, in the words of `wording`.
  package func markdown(_ wording: some ListeningSummaryWording) -> String {
    var lines = [
      "# \(wording.title(of: period))", "",
      "- \(wording.plays(totals.plays))",
      "- \(wording.playTime(milliseconds: totals.playTime))",
      "- \(wording.artists(totals.artists))",
      "- \(wording.playedThrough(albums: playedThroughAlbums, times: playedThroughTimes, window: playedThroughWindow, period: period))",
    ]
    lines += Self.albumTable(wording.topAlbums, of: albums, wording)
    lines += Self.artistTable(wording.topArtists, of: artists, wording)
    if let released, let year = releasedYear {
      lines += Self.albumTable(wording.topAlbums(from: year), of: released, wording)
    }
    return lines.joined(separator: "\n")
  }

  /// A heading and a table of the albums played through, or the words for none.
  private static func albumTable(
    _ title: String, of items: [RankedItem], _ wording: some ListeningSummaryWording
  ) -> [String] {
    let lines = ["", "## \(title)", ""]
    guard !items.isEmpty else { return lines + [wording.noAlbumsPlayedThrough] }
    var table = MarkdownTable(columns: [
      .init(wording.rankColumn, alignment: .trailing), .init(wording.albumColumn),
      .init(wording.artistColumn), .init(wording.playedThroughColumn, alignment: .trailing),
    ])
    for item in items {
      table.append([
        wording.number(item.rank), item.title, item.artist ?? wording.variousArtists,
        wording.number(item.plays),
      ])
    }
    return lines + table.lines
  }

  /// A heading and a table of the most played artists, or the words for no plays.
  private static func artistTable(
    _ title: String, of items: [RankedItem], _ wording: some ListeningSummaryWording
  ) -> [String] {
    let lines = ["", "## \(title)", ""]
    guard !items.isEmpty else { return lines + [wording.noPlays] }
    var table = MarkdownTable(columns: [
      .init(wording.rankColumn, alignment: .trailing), .init(wording.artistColumn),
      .init(wording.playsColumn, alignment: .trailing),
      .init(wording.playTimeColumn, alignment: .trailing),
    ])
    for item in items {
      table.append([
        wording.number(item.rank), item.title, wording.number(item.plays),
        wording.duration(milliseconds: item.playTime),
      ])
    }
    return lines + table.lines
  }
}
