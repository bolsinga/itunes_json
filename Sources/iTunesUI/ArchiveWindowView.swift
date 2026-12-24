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
  /// The model whose archive is watched while the window is shown.
  private let watched: ArchiveWindowModel?

  /// - Parameter archive: What the lists are read from. Without one, a ready window shows only
  ///   the counts.
  init(
    state: ArchiveWindowState, actions: ArchiveActions, archive: (any ArchiveReading)? = nil
  ) {
    self.state = state
    self.actions = actions
    self.archive = archive
    watched = nil
  }

  /// The window of a model: its state and its archive, with the actions given, which a host can
  /// wrap, such as to ask before a create. The model watches its archive while the window is
  /// shown, so a change from another process is shown too.
  public init(model: ArchiveWindowModel, actions: ArchiveActions) {
    state = model.state
    self.actions = actions
    archive = model.archive
    watched = model
  }

  public var body: some View {
    VStack(spacing: 16) {
      switch state {
      case .noDatabase:
        Message(
          LocalizedStringResource(
            "There is no archive database yet.", bundle: #bundle,
            comment: "What the window says when there is no archive database."))
        button(createDatabase, actions.create)
      case .needsRecreate:
        Message(
          LocalizedStringResource(
            "The archive database is of another version. Create it again.", bundle: #bundle,
            comment: "What the window says when the archive database has an older schema."))
        button(createDatabase, actions.create)
      case .interruptedUpdate:
        Message(
          LocalizedStringResource(
            "The archive database was left in the middle of an update. Updating it repairs it.",
            bundle: #bundle,
            comment: "What the window says when an update of the archive database was stopped."))
        button(
          LocalizedStringResource(
            "Update Archive Database", bundle: #bundle,
            comment: "A button that updates the archive database with the newer snapshots."),
          actions.update)
      case .ready(let counts):
        CountsView(counts: counts)
        if let archive { ReportsView(reader: archive, counts: counts) }
        // The counts and the picker of the reports stay at the top, and the buttons at the bottom,
        // so they do not move when a report that is shorter or taller is chosen.
        Spacer(minLength: 0)
        buttons
      case .working(let progress, let last):
        if let last { CountsView(counts: last) }
        ProgressView(value: Double(progress.applied), total: Double(max(progress.total, 1)))
        Text(Self.progress(progress, locale: locale))
          .font(.caption)
          .foregroundStyle(.secondary)
        button(
          LocalizedStringResource(
            "Cancel", bundle: #bundle,
            comment: "A button that stops the update of the archive database."),
          actions.cancel)
      case .cancelling:
        ProgressView()
        Text(
          "Cancelling…", bundle: #bundle,
          comment: "What the window says while an update of the archive database stops."
        )
        .foregroundStyle(.secondary)
      case .failed(let message):
        Text(message).multilineTextAlignment(.center)
        buttons
      }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .task(id: watched.map(ObjectIdentifier.init)) {
      await watched?.watch()
    }
  }

  @Environment(\.locale) private var locale

  /// "120 of 800 snapshots", how far an update is.
  static func progress(_ progress: ArchiveProgress, locale: Locale = .current) -> String {
    let applied = progress.applied.formatted(.number.locale(locale))
    let total = progress.total.formatted(.snapshots.locale(locale))
    return String(
      localized: LocalizedStringResource(
        "\(applied) of \(total)", locale: locale, bundle: #bundle,
        comment:
          "How far an update of the archive database is. The first variable is a number; the second is a number of snapshots, such as 800 snapshots."
      ))
  }

  private var createDatabase: LocalizedStringResource {
    LocalizedStringResource(
      "Create Archive Database", bundle: #bundle,
      comment: "A button that creates the archive database from the snapshots.")
  }

  @ViewBuilder
  private var buttons: some View {
    HStack {
      button(
        LocalizedStringResource(
          "Update", bundle: #bundle,
          comment: "A button that updates the archive database with the newer snapshots."),
        actions.update)
      button(
        LocalizedStringResource(
          "Create Again", bundle: #bundle,
          comment: "A button that creates the archive database again from every snapshot."),
        actions.create)
    }
  }

  @ViewBuilder
  private func button(_ title: LocalizedStringResource, _ action: (() -> Void)?) -> some View {
    if let action {
      Button(action: action) { Text(title) }
    }
  }
}

private struct Message: View {
  let text: LocalizedStringResource

  init(_ text: LocalizedStringResource) { self.text = text }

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
      item(ReportWording.subjects(.artist, locale: locale), counts.artists)
      item(ReportWording.subjects(.album, locale: locale), counts.albums)
      item(ReportWording.subjects(.song, locale: locale), counts.songs)
      item(ReportWording.measure(.plays, locale: locale), counts.plays)
    }
    .frame(maxWidth: .infinity)
  }

  @Environment(\.locale) private var locale

  private func item(_ title: String, _ value: Int) -> some View {
    HStack(spacing: 6) {
      Text(title).foregroundStyle(.secondary)
      Text(value.formatted(.number.locale(locale))).monospacedDigit()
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
