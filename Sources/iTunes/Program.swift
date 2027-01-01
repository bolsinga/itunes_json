import ArgumentParser
import Foundation
import iTunesArchive

public struct Program: AsyncParsableCommand {
  public static let configuration = CommandConfiguration(
    commandName: "tunes",
    abstract: "A tool for working with iTunes data.",
    version: iTunesVersion,
    subcommands: [
      BackupCommand.self, ArchiveCommand.self, CountsCommand.self, TopCommand.self,
      YearsCommand.self, ReportCommand.self,
    ],
    defaultSubcommand: BackupCommand.self
  )

  public init() {}  // This is public and empty to help the compiler.

  /// `main()` called from top-level code in a `main.swift` resolves to the synchronous overload.
  /// Calling it from an `async` function picks the `AsyncParsableCommand` one.
  public static func asyncMain() async {
    await main()
  }
}
