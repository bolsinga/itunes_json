//
//  ArchiveCommand.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 4/6/25.
//

import ArgumentParser
import Foundation

struct ArchiveCommand: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "archive",
    abstract: "Create or update the archive database from a git repository.",
    version: iTunesVersion
  )

  @Flag(help: "Pass true if the archive database should be emptied before running.")
  var clear: Bool = false

  @OptionGroup var repositoryArguments: RepositoryArguments
  var repository: Repository { repositoryArguments.repository }

  /// Output Directory for batch results.
  @Option(
    help: "The path at which to create the archive database.",
    transform: ({
      let url = URL(filePath: $0, directoryHint: .isDirectory)
      let manager = FileManager.default
      if !manager.fileExists(atPath: url.relativePath) {
        try manager.createDirectory(at: url, withIntermediateDirectories: true)
      }

      return url
    })
  )
  var outputDirectory: URL?

  /// Optional file name to use.
  @Option(help: "File name to use when outputDirectory is used.")
  var fileName: String = "itunes"

  /// Outputfile where data will be writen, if outputDirectory is not specified.
  private var outputFile: URL {
    return (outputDirectory ?? .currentDirectory()).appending(path: fileName)
      .appendingPathExtension("db")
  }

  /// Print the tracks whose persistent ID may have changed, read from every snapshot.
  @Flag(help: .hidden)
  var idChanges: Bool = false

  /// Print what is wrong in the newest snapshot, which is the data to fix in Music.
  @Flag(help: "Print what is wrong in the newest snapshot, which is the data to fix in Music.")
  var report: Bool = false

  /// Compare the archive with a rebuild of its snapshots.
  @Flag(help: "Compare the archive with a rebuild of its snapshots, and fail if they differ.")
  var verify: Bool = false

  /// Applies the snapshots after the newest one the archive has.
  private func runArchive() async throws {
    let db = try Database(
      context: Database.Context(storage: .file(outputFile), loggingToken: nil))
    do {
      try await db.prepareArchive()
      let snapshots = try await repository.snapshots(after: try await db.archiveLastTag())
      let summary = try await db.archiveSnapshots(snapshots)
      print(summary.text)
      await db.close()
    } catch {
      await db.close()
      throw error
    }
  }

  /// Rebuilds every snapshot up to the newest one the archive has into a temporary file, and
  /// compares the two. An update and a rebuild must give the same archive, so a difference is a
  /// bug in the rules or in the step.
  private func runVerify() async throws {
    guard FileManager.default.fileExists(atPath: outputFile.path) else {
      throw ValidationError("There is no archive at \(outputFile.path).")
    }
    let archive = try Database(
      context: Database.Context(storage: .file(outputFile), loggingToken: nil))
    let rebuiltFile = FileManager.default.temporaryDirectory.appending(
      path: "\(UUID().uuidString).db")
    let rebuilt = try Database(
      context: Database.Context(storage: .file(rebuiltFile), loggingToken: nil))
    defer { try? FileManager.default.removeItem(at: rebuiltFile) }
    do {
      guard let last = try await archive.archiveLastTag() else {
        throw ValidationError("The archive has no snapshots.")
      }
      let snapshots = try await repository.snapshots(after: nil, through: last)
      let summary = try await rebuilt.archiveSnapshots(snapshots)
      let differences = try await archive.archiveDifferences(rebuiltAt: rebuiltFile.path)
      guard differences.isEmpty else { throw ArchiveVerifyError(differences: differences) }
      print(
        "The archive is equal to a rebuild of \(summary.applied) snapshot(s), through \(last).")
      await archive.close()
      await rebuilt.close()
    } catch {
      await archive.close()
      await rebuilt.close()
      throw error
    }
  }

  func validate() throws {
    if !report && !idChanges && outputDirectory == nil {
      throw ValidationError("Missing expected argument '--output-directory <output-directory>'")
    }
  }

  private func runReport() async throws {
    let snapshot = try await repository.newestSnapshot()
    print(ArchiveReport(tag: snapshot.tag, tracks: snapshot.item).text)
  }

  private func runIDChanges() async throws {
    let changes = try await repository.idChanges()
    print("\(changes.count) track(s) whose persistent ID may have changed.")
    for change in changes { print(change.text) }
  }

  func run() async throws {
    if idChanges { return try await runIDChanges() }
    if report { return try await runReport() }
    if verify { return try await runVerify() }
    if clear { _ = try? FileManager.default.removeItem(at: outputFile) }
    try await runArchive()
  }
}
