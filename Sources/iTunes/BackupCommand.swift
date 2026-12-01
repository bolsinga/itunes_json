//
//  BackupCommand.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/13/24.
//
import ArgumentParser
import Foundation
import iTunesArchive

/// The destination type for the Track data.
enum Destination: EnumerableFlag {
  /// Emit a JSON string representing the Tracks.
  case json
  /// Emit JSON representing the Tracks and add to a git repository
  case jsonGit

  fileprivate func outputFile(using directory: URL, name: String?) -> URL? {
    let name = name ?? "iTunes".defaultDestinationName
    return directory.appending(path: "\(name).\(filenameExtension)")
  }

  fileprivate var filenameExtension: String {
    switch self {
    case .json, .jsonGit:
      "json"
    }
  }
}

extension Source: EnumerableFlag {}

struct BackupCommand: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "backup",
    abstract: "Backs up music data.",
    version: iTunesVersion
  )

  /// Input source type.
  @Flag(help: "Input Source type. Where Track data is being read from.") var source: Source =
    .itunes

  /// Output destination type.
  @Flag(help: "Output Destination type. Format Track data will be written out as.") var destination:
    Destination = .json
  /// Should Tracks be reduced
  @Flag(
    help:
      "Reduce Tracks to minimum required fields and music related only. Defaults to false."
  ) var reduce: Bool = false

  /// Report what is wrong in the data, and do not back it up.
  @Flag(
    help:
      "Print what is wrong in the library data now, as the archive finds it, and do not back it up. Uses the same Input Source and --reduce as a backup, and ignores the destination."
  ) var report: Bool = false

  /// Optional Output Directory for output file.
  @Option(
    help:
      "The path at which to create the output file. If possible, writes to standard output if not provided.",
    transform: ({
      let url = URL(filePath: $0, directoryHint: .isDirectory)
      let manager = FileManager.default
      if !manager.fileExists(atPath: url.relativePath) {
        try manager.createDirectory(at: url, withIntermediateDirectories: true)
      }

      return url
    })
  )
  var outputDirectory: URL? = nil

  /// Optional file name to use. Default is 'iTunes-yyyy-MM-dd". Its extension is always based upon the --destination.
  @Option(
    help:
      "Optional file name to use when outputDirectory is used. If not set, the file name will be based upon the current date. Ignored by --json-git, which always writes itunes.json."
  )
  var fileName: String?

  /// Output-file where data will be written, if outputDirectory is not specified.
  private var outputFile: URL? {
    guard let outputDirectory else { return nil }

    return destination.outputFile(using: outputDirectory, name: fileName)
  }

  /// Validates the input matrix.
  func validate() throws {
    // A report writes nothing, so it has no destination to check.
    guard !report else { return }
    switch destination {
    case .jsonGit:
      if outputDirectory == nil {
        throw ValidationError("\(destination) requires an outputDirectory to be set")
      }
    default:
      break
    }
  }

  private func tracks() async throws -> [Track] {
    try await source.gather(reduce: reduce)
  }

  private var output: Output {
    guard let outputFile else { return .standardOut }
    return .file(outputFile)
  }

  /// An empty track list throws, so a failed or unauthorized read cannot overwrite a backup or
  /// create an empty commit.
  private func emit(_ tracks: [Track]) async throws {
    enum EmitError: Error {
      case noTracks
    }
    guard !tracks.isEmpty else { throw EmitError.noTracks }

    let data = try tracks.sorted().jsonData()
    switch destination {
    case .json:
      try output.emit(data)
    case .jsonGit:
      guard let outputDirectory else {
        preconditionFailure(".jsonGit requires an output directory. failed validation")
      }
      try await GitBackupContext(
        repository: Repository(directory: outputDirectory), version: Self.configuration.version
      ).write(data: data)
    }
  }

  func run() async throws {
    if report {
      print(ArchiveReport(tag: "live", tracks: try await tracks()).text)
      return
    }
    try await emit(tracks())
  }
}
