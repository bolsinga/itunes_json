//
//  ArchiveWindowView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import SwiftUI
import iTunesArchive

/// The window for an archive. It holds no logic: it is a function of the state and the actions.
public struct ArchiveWindowView: View {
  let state: ArchiveWindowState
  let actions: ArchiveActions
  let archive: (any ArchiveReading)?

  /// - Parameter archive: What the lists are read from. Without one, a ready window shows only
  ///   the counts.
  public init(
    state: ArchiveWindowState, actions: ArchiveActions, archive: (any ArchiveReading)? = nil
  ) {
    self.state = state
    self.actions = actions
    self.archive = archive
  }

  public var body: some View {
    VStack(spacing: 16) {
      switch state {
      case .noDatabase:
        Message("There is no archive database yet.")
        button("Create Archive Database", actions.create)
      case .needsRecreate:
        Message("The archive database is of another version. Create it again.")
        button("Create Archive Database", actions.create)
      case .interruptedUpdate:
        Message("The archive database was left in the middle of an update. Updating it repairs it.")
        button("Update Archive Database", actions.update)
      case .ready(let counts):
        CountsView(counts: counts)
        if let archive { ReportsView(reader: archive, counts: counts) }
        buttons
      case .working(let progress, let last):
        if let last { CountsView(counts: last) }
        ProgressView(value: Double(progress.applied), total: Double(max(progress.total, 1)))
        Text("\(progress.applied) of \(progress.total) snapshots")
          .font(.caption)
          .foregroundStyle(.secondary)
        button("Cancel", actions.cancel)
      case .cancelling:
        ProgressView()
        Text("Cancelling…")
          .foregroundStyle(.secondary)
      case .failed(let message):
        Message(message)
        buttons
      }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  @ViewBuilder
  private var buttons: some View {
    HStack {
      button("Update", actions.update)
      button("Create Again", actions.create)
    }
  }

  @ViewBuilder
  private func button(_ title: String, _ action: (() -> Void)?) -> some View {
    if let action {
      Button(title, action: action)
    }
  }
}

private struct Message: View {
  let text: String

  init(_ text: String) { self.text = text }

  var body: some View {
    Text(text)
      .multilineTextAlignment(.center)
  }
}

/// The counts, in one line across the window.
private struct CountsView: View {
  let counts: ArchiveCounts

  var body: some View {
    HStack(spacing: 24) {
      item("Artists", counts.artists)
      item("Albums", counts.albums)
      item("Songs", counts.songs)
      item("Plays", counts.plays)
    }
    .frame(maxWidth: .infinity)
  }

  private func item(_ title: String, _ value: Int) -> some View {
    HStack(spacing: 6) {
      Text(title).foregroundStyle(.secondary)
      Text(value.formatted()).monospacedDigit()
    }
    .accessibilityElement(children: .combine)
  }
}

#Preview("No database") {
  ArchiveWindowView(state: .noDatabase, actions: ArchiveActions(create: {}))
}

#Preview("Needs recreate") {
  ArchiveWindowView(state: .needsRecreate, actions: ArchiveActions(create: {}))
}

#Preview("Interrupted update") {
  ArchiveWindowView(state: .interruptedUpdate, actions: ArchiveActions(update: {}))
}

#Preview("Ready") {
  ArchiveWindowView(
    state: .ready(ArchiveCounts(artists: 1234, songs: 20_345, albums: 2345, plays: 456_789)),
    actions: ArchiveActions(create: {}, update: {}))
}

#Preview("Working") {
  ArchiveWindowView(
    state: .working(
      ArchiveProgress(applied: 120, total: 800),
      last: ArchiveCounts(artists: 1234, songs: 20_345, albums: 2345, plays: 456_789)),
    actions: ArchiveActions(cancel: {}))
}

#Preview("Cancelling") {
  ArchiveWindowView(state: .cancelling, actions: ArchiveActions())
}

#Preview("Failed") {
  ArchiveWindowView(
    state: .failed(message: "Cannot read 2024-05-01: the snapshot is not JSON."),
    actions: ArchiveActions(create: {}, update: {}))
}
