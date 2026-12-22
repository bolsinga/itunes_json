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
/// has a way to make one. It never asks for a location.
@Observable
@MainActor
public final class ArchiveWindowModel {
  private(set) var state: ArchiveWindowState = .noDatabase

  private let file: URL
  private let maintainer: (any ArchiveMaintaining)?
  private let open: @Sendable (URL) throws -> any ArchiveReading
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
  ///   - open: Opens the archive at a file.
  init(
    file: URL, maintainer: (any ArchiveMaintaining)? = nil,
    open: @escaping @Sendable (URL) throws -> any ArchiveReading
  ) {
    self.file = file
    self.maintainer = maintainer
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
