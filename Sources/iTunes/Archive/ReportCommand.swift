//
//  ReportCommand.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import ArgumentParser
import Foundation
import iTunesArchive

struct ReportCommand: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "report",
    abstract: """
      Print a Markdown report of the plays of all time, a year or a month: the plays, play time, \
      artists and albums played through in order, then the most played albums and artists.
      """,
    version: iTunesVersion
  )

  @Option(
    help: """
      Only report the plays of this calendar year, in this machine's time zone. It adds the most \
      played albums of the songs from this year, their Year in Music.
      """)
  var year: Int?

  @Option(help: "Only report the plays of this month, 1 to 12, of --year.")
  var month: Int?

  @Option(help: "How many albums and artists each table has.")
  var top: Int = 10

  @OptionGroup var archive: ArchiveFileArguments

  func validate() throws {
    guard top > 0 else { throw ValidationError("--top must be more than 0.") }
    if let month {
      guard year != nil else { throw ValidationError("--month needs --year.") }
      guard (1...12).contains(month) else {
        throw ValidationError("The month must be 1 to 12.")
      }
    }
  }

  var period: PlayPeriod {
    guard let year else { return .allTime }
    guard let month else { return .year(year) }
    return .month(year: year, month: month)
  }

  func run() async throws {
    let store = try archive.store()
    let policy = ListeningPolicy.all()
    let history = try await store.listeningHistory(policy: policy)
    let summary = try await ListeningSummary.read(
      from: store, period: period, top: top, order: history.albumOrder(),
      timeZone: policy.timeZone)
    await store.close()
    print(summary.markdown(EnglishSummaryWording(timeZone: policy.timeZone)))
  }
}
