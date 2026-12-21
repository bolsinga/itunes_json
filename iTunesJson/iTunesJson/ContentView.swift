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
          Menu {
            Button {
              present(.repository)
            } label: {
              Text(Self.chooseRepository)
            }
            Button {
              present(.databaseDirectory)
            } label: {
              Text(Self.chooseDatabaseLocation)
            }
          } label: {
            Label {
              Text(
                "Locations",
                comment: "The menu of the folders of the snapshots and of the archive database.")
            } icon: {
              Image(systemName: "folder")
            }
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
        Text(
          "Create the archive database again?",
          comment: "Asks before the archive database is created again."),
        isPresented: $confirmingCreate
      ) {
        Button(role: .destructive) {
          coordinator.create()
        } label: {
          Text("Create", comment: "A button that creates the archive database again.")
        }
      } message: {
        Text(
          "It is built again from every snapshot. The database that is there stays until the new one is complete.",
          comment: "What creating the archive database again does.")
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
        LocalizedStringResource(
          "Choose the git repository that has the snapshots.",
          comment: "What the window asks for when no repository is chosen."),
        button: Self.chooseRepository, problem: problem
      ) { present(.repository) }
    } else if databaseDirectory == nil {
      Prompt(
        LocalizedStringResource(
          "Choose where the archive database is, or will be.",
          comment: "What the window asks for when no folder of the archive database is chosen."),
        button: Self.chooseDatabaseLocation, problem: problem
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

  private static let chooseRepository = LocalizedStringResource(
    "Choose Repository…", comment: "A button that chooses the git repository of the snapshots.")
  private static let chooseDatabaseLocation = LocalizedStringResource(
    "Choose Database Location…",
    comment: "A button that chooses the folder of the archive database."
  )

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
          problem = String(
            localized:
              "\(url.lastPathComponent): \(String(describing: error))",
            comment:
              "Why a folder cannot be used. The first variable is its name; the second is the error."
          )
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
  let message: LocalizedStringResource
  let button: LocalizedStringResource
  let problem: String?
  let action: () -> Void

  init(
    _ message: LocalizedStringResource, button: LocalizedStringResource, problem: String?,
    action: @escaping () -> Void
  ) {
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
      Button(action: action) { Text(button) }
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
