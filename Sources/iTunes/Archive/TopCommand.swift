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

  @Option(help: "What to rank by: plays, or time, which adds up the duration of every play.")
  var by: RankingMeasure = .plays

  @Option(help: "Only count the plays of this calendar year, in this machine's time zone.")
  var year: Int?

  @Option(help: "How many to print.")
  var limit: Int = 10

  @OptionGroup var archive: ArchiveFileArguments

  func validate() throws {
    guard limit > 0 else { throw ValidationError("The limit must be more than 0.") }
  }

  func run() async throws {
    let store = try archive.store()
    let items = try await store.top(
      subject, by: by, in: year.map { .year($0) } ?? .allTime, limit: limit)
    await store.close()
    if items.isEmpty { print("No plays.") }
    for item in items { print(item.text()) }
  }
}

extension RankingSubject: ExpressibleByArgument {}
extension RankingMeasure: ExpressibleByArgument {}
