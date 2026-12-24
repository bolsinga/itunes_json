//
//  ArchiveWindowModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Foundation
import Observation
import iTunesArchive

/// Opens the archive at a location, shows its counts, and runs a create or an update when the host
/// has a way to make one. It never asks for a location. While a host watches, a change that another
/// process makes to the archive, such as `tunes archive`, is read too.
@Observable
@MainActor
public final class ArchiveWindowModel {
  private(set) var state: ArchiveWindowState = .noDatabase

  private let file: URL
  private let maintainer: (any ArchiveMaintaining)?
  private let open: @Sendable (URL) throws -> any ArchiveReading
  /// The changes to the entries of a folder.
  private let changes: @Sendable (URL) -> AsyncStream<Void>
  /// The quiet after a change before the archive is read again, so a burst of changes reads once.
  private let settle: @Sendable () async throws -> Void
  private var reader: (any ArchiveReading)?
  private var run: Task<Void, Never>?

  /// - Parameters:
  ///   - file: The archive database. It may not be there yet.
  ///   - maintainer: Makes the archive. A host that ships its own database has none, and the
  ///     model can only open and show.
  public convenience init(file: URL, maintainer: (any ArchiveMaintaining)? = nil) {
    self.init(file: file, maintainer: maintainer) { try ArchiveStore(file: $0) }
  }

  /// - Parameters:
  ///   - file: The archive database. It may not be there yet.
  ///   - maintainer: Makes the archive, or nil to only open and show.
  ///   - changes: The changes to the entries of a folder.
  ///   - settle: The quiet after a change before the archive is read again.
  ///   - open: Opens the archive at a file.
  init(
    file: URL, maintainer: (any ArchiveMaintaining)? = nil,
    changes: @escaping @Sendable (URL) -> AsyncStream<Void> = FolderChanges.stream(of:),
    settle: @escaping @Sendable () async throws -> Void = {
      try await Task.sleep(for: .seconds(1))
    },
    open: @escaping @Sendable (URL) throws -> any ArchiveReading
  ) {
    self.file = file
    self.maintainer = maintainer
    self.changes = changes
    self.settle = settle
    self.open = open
  }

  /// The archive to ask for more than the counts, once it opens.
  var archive: (any ArchiveReading)? { reader }

  public var isWorking: Bool {
    switch state {
    case .working, .cancelling: true
    default: false
    }
  }

  public var actions: ArchiveActions {
    guard maintainer != nil else { return ArchiveActions() }
    switch state {
    case .working: return ArchiveActions(cancel: { [weak self] in self?.cancel() })
    case .cancelling: return ArchiveActions()
    case .noDatabase, .needsRecreate:
      return ArchiveActions(create: { [weak self] in self?.create() })
    case .ready, .interruptedUpdate, .failed:
      return ArchiveActions(
        create: { [weak self] in self?.create() }, update: { [weak self] in self?.update() })
    }
  }

  /// Opens the archive and shows what it holds. A cold launch calls this.
  public func load() async {
    guard !isWorking else { return }
    state = await currentState()
  }

  /// Reads the archive again each time its folder changes and then is quiet for a moment, until the
  /// task that calls this is cancelled. The counts have the version of the file, so the reports read
  /// again only when the archive is another one, even if its counts are the same.
  public func watch() async {
    var pending: Task<Void, Never>?
    for await _ in changes(file.deletingLastPathComponent()) {
      // Each change starts the quiet again.
      pending?.cancel()
      pending = Task { [weak self, settle] in
        do {
          try await settle()
        } catch {
          return
        }
        await self?.refresh()
      }
    }
    if Task.isCancelled {
      pending?.cancel()
    } else {
      await pending?.value
    }
  }

  /// Reads the archive again after a change from outside the window. The window's own run reads it
  /// when it ends. Another process that is still writing can fail a read or leave its journal, so
  /// only a state that is sure replaces the one that is shown, and the change that ends the write
  /// reads again.
  private func refresh() async {
    guard !isWorking else { return }
    let next = await currentState()
    guard !isWorking else { return }
    switch next {
    case .ready, .noDatabase, .needsRecreate:
      if next != state { state = next }
    case .interruptedUpdate, .failed, .working, .cancelling:
      break
    }
  }

  /// Makes the archive again, which replaces the file, so the file is let go of first. SQLite
  /// reports a file that is replaced while a connection has it open.
  public func create() {
    start(letGoOfTheFile: true) { $0.create() }
  }

  public func update() {
    start { $0.update() }
  }

  /// Stops the run. The state is `.cancelling` until it has.
  public func cancel() {
    guard case .working = state else { return }
    state = .cancelling
    run?.cancel()
  }

  /// Waits for the run that is going, if there is one.
  public func finished() async {
    await run?.value
  }

  private func start(
    letGoOfTheFile: Bool = false,
    _ make:
      @escaping @Sendable (any ArchiveMaintaining) -> AsyncThrowingStream<
        ArchiveProgress, any Error
      >
  ) {
    guard let maintainer, !isWorking else { return }
    var last: ArchiveCounts?
    if case .ready(let counts) = state { last = counts }
    state = .working(ArchiveProgress(applied: 0, total: 0), last: last)
    run = Task { [weak self] in
      if letGoOfTheFile { await self?.reader?.close() }
      var failure: (any Error)?
      do {
        for try await progress in make(maintainer) {
          self?.progressed(progress, last: last)
        }
      } catch {
        failure = error
      }
      await self?.finish(failure: failure)
    }
  }

  private func progressed(_ progress: ArchiveProgress, last: ArchiveCounts?) {
    // After a cancel, the progress that was already on its way is not shown.
    guard case .working = state else { return }
    state = .working(progress, last: last)
  }

  private func finish(failure: (any Error)?) async {
    // A run that stopped for its cancel is not a failure, and shows what the archive holds.
    if let failure, !(failure is CancellationError) {
      state = .failed(message: failure.message)
      return
    }
    state = await currentState()
  }

  /// The state for what the archive at the location holds.
  private func currentState() async -> ArchiveWindowState {
    do {
      let reader = try reader ?? open(file)
      self.reader = reader
      return .ready(try await reader.counts())
    } catch ArchiveRunError.noArchive {
      reader = nil
      return .noDatabase
    } catch ArchiveReadError.schemaVersion {
      return .needsRecreate
    } catch ArchiveReadError.interruptedUpdate {
      return .interruptedUpdate
    } catch {
      return .failed(message: error.message)
    }
  }
}

extension Error {
  fileprivate var message: String {
    String(describing: self)
  }
}
