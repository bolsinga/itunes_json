//
//  ContentView.swift
//  iTunesJson
//
//  Created by Greg Bolsinga on 11/30/26.
//

import SwiftUI
import iTunes
import iTunesUI

struct ContentView: View {
  /// What `fileImporter` is asked for.
  private enum Choosing: Identifiable {
    case repository, databaseDirectory
    var id: Self { self }
  }

  let coordinator: ArchiveCoordinator
  @Binding var repository: URL?
  @Binding var databaseDirectory: URL?
  let databaseName: String

  /// What the open panel is for. It is kept after the panel closes, until the result is handled.
  @State private var choosing: Choosing?
  @State private var isImporting = false
  @State private var problem: String?
  @State private var confirmingCreate = false

  private var file: URL? {
    databaseDirectory.map { ArchiveLocations.file(in: $0, named: databaseName) }
  }

  var body: some View {
    content
      .toolbar {
        ToolbarItem {
          Menu("Locations", systemImage: "folder") {
            Button("Choose Repository…") { present(.repository) }
            Button("Choose Database Location…") { present(.databaseDirectory) }
          }
        }
      }
      .fileImporter(
        isPresented: $isImporting,
        allowedContentTypes: [.folder]
      ) { result in
        guard case .success(let url) = result else { return }
        choose(url, for: choosing)
      }
      .confirmationDialog(
        "Create the archive database again?", isPresented: $confirmingCreate
      ) {
        Button("Create", role: .destructive) { coordinator.create() }
      } message: {
        Text(
          "It is built again from every snapshot. The database that is there stays until the new one is complete."
        )
      }
      .task(id: [repository, file]) {
        guard let repository, let file else { return }
        await coordinator.configure(repository: repository, file: file)
      }
      .focusedSceneValue(\.archiveActions, archiveActions)
  }

  @ViewBuilder
  private var content: some View {
    if repository == nil {
      Prompt(
        "Choose the git repository that has the snapshots.", button: "Choose Repository…",
        problem: problem
      ) { present(.repository) }
    } else if databaseDirectory == nil {
      Prompt(
        "Choose where the archive database is, or will be.", button: "Choose Database Location…",
        problem: problem
      ) { present(.databaseDirectory) }
    } else if let model = coordinator.model {
      ArchiveWindowView(
        state: model.state, actions: windowActions(for: model), archive: model.archive
      )
      .environment(\.copyMarkdown, .copyToPasteboard)
      .environment(\.exportMarkdown, .saveToFile)
    } else {
      ProgressView()
    }
  }

  /// The window's buttons ask first before a create replaces a database.
  private func windowActions(for model: ArchiveWindowModel) -> ArchiveActions {
    var actions = model.actions
    if actions.create != nil {
      let exists = file.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
      actions.create = { if exists { confirmingCreate = true } else { coordinator.create() } }
    }
    if actions.update != nil { actions.update = { coordinator.update() } }
    return actions
  }

  private var archiveActions: ArchiveActions? {
    coordinator.model.map(windowActions(for:))
  }

  private func present(_ choice: Choosing) {
    choosing = choice
    isImporting = true
  }

  private func choose(_ url: URL, for choice: Choosing?) {
    switch choice {
    case .repository:
      Task {
        do {
          try await ArchiveLocations.validateRepository(at: url)
          problem = nil
          repository = url
        } catch {
          problem = "\(url.lastPathComponent): \(error)"
        }
      }
    case .databaseDirectory:
      problem = nil
      databaseDirectory = url
    case nil:
      break
    }
  }
}

private struct Prompt: View {
  let message: String
  let button: String
  let problem: String?
  let action: () -> Void

  init(_ message: String, button: String, problem: String?, action: @escaping () -> Void) {
    self.message = message
    self.button = button
    self.problem = problem
    self.action = action
  }

  var body: some View {
    VStack(spacing: 12) {
      Text(message)
      if let problem {
        Text(problem).foregroundStyle(.red)
      }
      Button(button, action: action)
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
