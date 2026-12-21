//
//  ListeningSettingsView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/9/26.
//

import SwiftUI

/// The settings of the listening reports, for the settings of the app.
public struct ListeningSettingsView: View {
  @AppStorage(ListeningSettings.sinceYearKey) private var sinceYear = ListeningSettings
    .defaultSinceYear
  @AppStorage(ListeningSettings.showSnapshotsKey) private var showSnapshots = ListeningSettings
    .defaultShowSnapshots
  @AppStorage(ListeningSettings.estimatePlaysKey) private var estimatePlays = ListeningSettings
    .defaultEstimatePlays

  public init() {}

  public var body: some View {
    // A stack and not a `Form`, which on the Mac is a scroll view that the window does not make
    // room for.
    VStack(alignment: .leading, spacing: 10) {
      Picker(selection: $sinceYear.showing { ListeningSettings.validSinceYear($0) }) {
        ForEach(ListeningSettings.sinceYearOptions(including: sinceYear), id: \.self) {
          if $0 == 0 {
            Text("All Time", bundle: #bundle, comment: "A choice to show the whole history.")
              .tag($0)
          } else {
            Text(String($0)).tag($0)
          }
        }
      } label: {
        Text(
          "Start of the history", bundle: #bundle,
          comment: "The label of the setting of the year the reports start in.")
      }
      caption(
        Text(
          "The reports of what was listened to over time start in this year.", bundle: #bundle,
          comment: "What the setting of the start of the history does."))
      Toggle(isOn: $estimatePlays) {
        Text(
          "Estimate the plays that have no time in By Year and By Month", bundle: #bundle,
          comment: "The setting that estimates when the plays with no time were played.")
      }
      caption(
        Text(
          "When a song is played more than once between two snapshots, Music keeps the time of only the last play. The others are spread over the time they were played in, and shown beside the plays that have a time. It is an estimate, and less sure for the years that have snapshots far apart. By Month then shows every year, whatever the start of the history is.",
          bundle: #bundle, comment: "What the setting of the estimate does."))
      Toggle(isOn: $showSnapshots) {
        Text(
          "Show the snapshots in By Year", bundle: #bundle,
          comment: "The setting that shows how many snapshots were made in each year.")
      }
      caption(
        Text(
          "How many snapshots were made in each year, as a chart, in the list and in the Markdown, to see how the plays were found.",
          bundle: #bundle, comment: "What the setting of the snapshots does."))
    }
    // The window is as tall as all of the text, which wraps to its width.
    .padding(20)
    .frame(width: 460)
    .fixedSize(horizontal: false, vertical: true)
  }

  /// What a setting does, in as many lines as it needs.
  private func caption(_ text: Text) -> some View {
    text
      .font(.caption)
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
  }
}

#Preview {
  ListeningSettingsView()
}
