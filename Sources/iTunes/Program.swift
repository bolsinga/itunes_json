import ArgumentParser
import Foundation

public struct Program: AsyncParsableCommand {
  public static let configuration = CommandConfiguration(
    commandName: "tunes",
    abstract: "A tool for working with iTunes data.",
    version: iTunesVersion,
    subcommands: [
      BackupCommand.self, ArchiveCommand.self,
    ],
    defaultSubcommand: BackupCommand.self
  )

  public init() {}  // This is public and empty to help the compiler.
}
