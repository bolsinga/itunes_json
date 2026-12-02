//
//  ArchiveCoordinator.swift
//  iTunesJson
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import Observation
import iTunes
import iTunesUI

/// Owns the model of the archive, and so the run, for the whole app. `WindowGroup` makes a view per
/// window and `@AppStorage` is shared, so a run kept in a window could have a second writer on the
/// same file, or a location that changes under it. Closing a window does not cancel the run.
@Observable
@MainActor
final class ArchiveCoordinator {
  private(set) var model: ArchiveWindowModel?

  private var locations: (repository: URL, file: URL)?
  private var activity: (any NSObjectProtocol)?

  var isWorking: Bool { model?.isWorking ?? false }

  /// Shows the archive at `file`, made from `repository`. The locations a run started with are
  /// kept until it ends, so a change in the middle of one waits for it.
  func configure(repository: URL, file: URL) async {
    guard !isWorking else { return }
    if let locations, locations.repository == repository, locations.file == file, model != nil {
      return
    }
    locations = (repository, file)
    let model = ArchiveWindowModel(
      file: file, maintainer: ArchiveLocations.maintainer(repository: repository, file: file))
    self.model = model
    await model.load()
  }

  func create() { run { $0.create() } }

  func update() { run { $0.update() } }

  func cancel() { model?.cancel() }

  /// The app does not sleep or nap while a run lasts.
  private func run(_ start: (ArchiveWindowModel) -> Void) {
    guard let model, !model.isWorking else { return }
    start(model)
    activity = ProcessInfo.processInfo.beginActivity(
      options: [.userInitiated, .suddenTerminationDisabled], reason: "Updating the archive")
    Task {
      await model.finished()
      if let activity { ProcessInfo.processInfo.endActivity(activity) }
      activity = nil
    }
  }
}
