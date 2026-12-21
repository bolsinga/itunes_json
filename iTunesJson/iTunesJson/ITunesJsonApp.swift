//
//  ITunesJsonApp.swift
//  iTunesJson
//
//  Created by Greg Bolsinga on 11/30/26.
//

import AppKit
import SwiftUI
import iTunesUI

/// Asks before quitting while a run is going.
final class AppDelegate: NSObject, NSApplicationDelegate {
  @MainActor static var coordinator: ArchiveCoordinator?

  @MainActor
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard Self.coordinator?.isWorking == true else { return .terminateNow }
    let alert = NSAlert()
    alert.messageText = String(
      localized: "The archive is being updated.",
      comment: "The title of the alert when the app is quit during an update.")
    alert.informativeText = String(
      localized: "Quitting now stops it. The snapshots already applied are kept.",
      comment: "What quitting during an update does.")
    alert.addButton(
      withTitle: String(
        localized: "Keep Running", comment: "A button that keeps the app running during an update.")
    )
    alert.addButton(
      withTitle: String(localized: "Quit", comment: "A button that quits the app during an update.")
    )
    return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
  }
}

struct ITunesJsonApp: App {
  @NSApplicationDelegateAdaptor private var delegate: AppDelegate

  // These belong to the whole app, so they are not `@SceneStorage`. The app is not sandboxed, so a
  // path chosen in one launch works in the next.
  @AppStorage("repositoryLocation") private var repository: URL?
  @AppStorage("databaseDirectory") private var databaseDirectory: URL?
  @AppStorage("databaseName") private var databaseName = "itunes"

  @State private var coordinator = ArchiveCoordinator()

  var body: some Scene {
    WindowGroup {
      ContentView(
        coordinator: coordinator, repository: $repository, databaseDirectory: $databaseDirectory,
        databaseName: databaseName
      )
      .onAppear { AppDelegate.coordinator = coordinator }
    }
    .commands { ArchiveCommands() }
    // The settings of the listening reports, in the window of the app's settings (Command-comma).
    Settings { ListeningSettingsView() }
  }
}
