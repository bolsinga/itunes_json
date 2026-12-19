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
      Picker(
        "Start of the history",
        selection: $sinceYear.showing { ListeningSettings.validSinceYear($0) }
      ) {
        ForEach(ListeningSettings.sinceYearOptions(including: sinceYear), id: \.self) {
          Text($0 == 0 ? "All Time" : String($0)).tag($0)
        }
      }
      caption("The reports of what was listened to over time start in this year.")
      Toggle("Estimate the plays that have no time in By Year and By Month", isOn: $estimatePlays)
      caption(
        "A play that Music did not date is spread over the time it was played in, and is shown beside the plays that have a date. It is an estimate, and less sure for the years that have snapshots far apart. By Month then shows every year, whatever the start of the history is."
      )
      Toggle("Show the snapshots in By Year", isOn: $showSnapshots)
      caption(
        "How many snapshots were made in each year, as a chart, in the list and in the Markdown, to see how the plays were found."
      )
    }
    // The window is as tall as all of the text, which wraps to its width.
    .padding(20)
    .frame(width: 460)
    .fixedSize(horizontal: false, vertical: true)
  }

  /// What a setting does, in as many lines as it needs.
  private func caption(_ text: String) -> some View {
    Text(text)
      .font(.caption)
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
  }
}

#Preview {
  ListeningSettingsView()
}
