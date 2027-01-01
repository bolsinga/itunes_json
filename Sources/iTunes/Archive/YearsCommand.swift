//
//  YearsCommand.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import ArgumentParser
import Foundation
import iTunesArchive

struct YearsCommand: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "years",
    abstract:
      "Print how often and for how long songs were played in each year of the archive, or in one year or month.",
    version: iTunesVersion
  )

  @Option(
    help: "Only print the plays and play time of this calendar year, in this machine's time zone.")
  var year: Int?

  @Option(help: "Only print the plays and play time of this month, 1 to 12, of --year.")
  var month: Int?

  @OptionGroup var archive: ArchiveFileArguments

  func validate() throws {
    if let month {
      guard year != nil else { throw ValidationError("--month needs --year.") }
      guard (1...12).contains(month) else {
        throw ValidationError("The month must be 1 to 12.")
      }
    }
  }

  func run() async throws {
    let store = try archive.store()
    if let year {
      let plays = try await store.plays(in: year, month: month)
      await store.close()
      print(plays.text())
      return
    }
    let years = try await store.playsPerYear()
    await store.close()
    if years.isEmpty { print("No plays.") }
    for year in years { print(year.text()) }
  }
}
