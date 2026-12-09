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

  public init() {}

  public var body: some View {
    Form {
      Picker(
        "Start of the history",
        selection: $sinceYear.showing { ListeningSettings.validSinceYear($0) }
      ) {
        ForEach(ListeningSettings.sinceYearOptions(including: sinceYear), id: \.self) {
          Text($0 == 0 ? "All Time" : String($0)).tag($0)
        }
      }
      Text("The reports of what was listened to over time start in this year.")
        .font(.caption)
        .foregroundStyle(.secondary)
      Toggle("Show the snapshots in By Year", isOn: $showSnapshots)
      Text(
        "How many snapshots were made in each year, as a chart, in the list and in the Markdown, to see how the plays were found."
      )
      .font(.caption)
      .foregroundStyle(.secondary)
    }
    .padding()
    .frame(width: 420)
  }
}

#Preview {
  ListeningSettingsView()
}
