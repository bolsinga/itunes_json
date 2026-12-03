//
//  ArchiveLocations.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import iTunesArchive

/// What a host needs to make an archive from a git repository, without the commands.
public enum ArchiveLocations {
  /// Why a directory is not a repository of snapshots.
  public enum RepositoryProblem: Error, Equatable, CustomStringConvertible {
    case notGitRepository
    case noSnapshots

    public var description: String {
      switch self {
      case .notGitRepository: "Not a git repository"
      case .noSnapshots: "No snapshots found"
      }
    }
  }

  /// The archive file in `directory`, named like `archive --file-name`.
  public static func file(in directory: URL, named name: String = "itunes") -> URL {
    directory.appending(path: name).appendingPathExtension("db")
  }

  /// Throws a `RepositoryProblem` unless `directory` is a git repository with snapshot tags.
  public static func validateRepository(at directory: URL) async throws {
    let git = Repository(directory: directory).git
    let tags: [String]
    do {
      try await git.status()
      tags = try await git.tags()
    } catch {
      throw RepositoryProblem.notGitRepository
    }
    guard !tags.stampOrderedMatching(after: nil).isEmpty else {
      throw RepositoryProblem.noSnapshots
    }
  }

  /// Creates and updates the archive `file` from the snapshots in the repository `directory`.
  public static func maintainer(repository directory: URL, file: URL) -> any ArchiveMaintaining {
    GitArchive(file: file, repository: Repository(directory: directory))
  }
}
