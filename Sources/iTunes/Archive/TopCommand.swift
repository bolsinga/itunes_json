//
//  TopCommand.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/1/26.
//

import ArgumentParser
import Foundation
import iTunesArchive

struct TopCommand: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "top",
    abstract: "Print the most played artists, albums or songs of the archive, by plays or by time.",
    version: iTunesVersion
  )

  @Argument(help: "What to rank: artist, album or song.")
  var subject: RankingSubject

  @Option(
    help: """
      What to rank by: plays; time, which adds up the duration of every play; or through, the \
      times an album was played through in order, which only albums can be ranked by.
      """)
  var by: TopMeasure = .plays

  @Option(help: "Only count the plays of this calendar year, in this machine's time zone.")
  var year: Int?

  @Option(
    help: """
      Only count the plays of the songs from this year, their Year in Music. With --year of the \
      same year, it ranks that year's music by its plays that year.
      """)
  var released: Int?

  @Option(help: "How many to print.")
  var limit: Int = 10

  @OptionGroup var archive: ArchiveFileArguments

  func validate() throws {
    guard limit > 0 else { throw ValidationError("The limit must be more than 0.") }
    guard released == nil || by != .through else {
      throw ValidationError("The albums played through cannot be limited to a year of songs.")
    }
    guard TopMeasure.measures(of: subject).contains(by) else {
      throw ValidationError("Only albums can be ranked by through.")
    }
  }

  private var period: PlayPeriod { year.map { .year($0) } ?? .allTime }

  func run() async throws {
    let store = try archive.store()
    switch by.ranking {
    case .some(let measure):
      let items = try await store.top(
        subject, by: measure, in: period, released: released, limit: limit)
      await store.close()
      if items.isEmpty { print("No plays.") }
      for item in items { print(item.text()) }
    case .none:
      let policy = ListeningPolicy.all()
      let history = try await store.listeningHistory(policy: policy)
      await store.close()
      let order = history.albumOrder()
      for line in try Self.playedThroughLines(
        of: order, in: period, timeZone: policy.timeZone, limit: limit)
      {
        print(line)
      }
    }
  }

  /// What `--by through` prints: the days whose plays have times, which are the only ones whose
  /// order is known, in the year when there is one, and then the albums played through the most.
  static func playedThroughLines(
    of order: AlbumOrder, in period: PlayPeriod, timeZone: TimeZone, limit: Int,
    locale: Locale = .current
  ) throws -> [String] {
    let window: DateInterval
    switch try PlayedThroughWindow(order: order, period: period, timeZone: timeZone) {
    case .noSessions:
      return ["No sessions: too few plays have times to know the order they were played in."]
    case .noDays:
      let name = period == .allTime ? "the history" : period.name
      return ["No plays with times in \(name), so the order they were played in is not known."]
    case .days(let days): window = days
    }
    let items = try order.mostPlayedThrough(in: period, timeZone: timeZone, limit: limit)
    return [
      "Albums played through in order, from the plays with times, \(window.daysText(timeZone: timeZone, locale: locale))."
    ] + (items.isEmpty ? ["No albums played through."] : items.map { $0.playedThroughText })
  }
}

extension TopMeasure: ExpressibleByArgument {}
extension RankingSubject: ExpressibleByArgument {}
