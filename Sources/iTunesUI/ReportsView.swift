//
//  ReportsView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import SwiftUI
import iTunesArchive

/// The reports of an archive, one at a time.
public struct ReportsView: View {
  /// What a report is called and stored as.
  enum Report: String, CaseIterable {
    case top
    case years
    case months
    case onThisDate
    case overTime
    case monthGrid
    case yearToDate
    case calendar
    case changes
    case longRun
    case added
  }

  /// This is per window, so it is `@SceneStorage`, and it is stored as its raw value.
  @SceneStorage("reports.selected") private var selected = Report.top.rawValue

  let reader: any ArchiveReading
  let counts: ArchiveCounts?
  /// The listening history, which the reports that use it share.
  @State private var history: ListeningHistoryStore

  public init(reader: any ArchiveReading, counts: ArchiveCounts? = nil) {
    self.reader = reader
    self.counts = counts
    _history = State(initialValue: ListeningHistoryStore(reader: reader))
  }

  public var body: some View {
    VStack(spacing: 8) {
      // The reports are side by side when they fit, and a menu when the window is narrow.
      ViewThatFits(in: .horizontal) {
        picker.pickerStyle(.segmented)
        picker.pickerStyle(.menu)
      }
      .labelsHidden()
      switch Report(rawValue: selected) ?? .top {
      case .top: TopListView(reader: reader, counts: counts)
      case .years: PlaysPerYearView(reader: reader, history: history, counts: counts)
      case .months: PlaysByMonthView(history: history, counts: counts)
      case .onThisDate: OnThisDateView(history: history, counts: counts)
      case .overTime: OverTimeView(history: history, counts: counts)
      case .monthGrid: MonthGridView(history: history, counts: counts)
      case .yearToDate: YearToDateView(history: history, counts: counts)
      case .calendar: YearCalendarView(history: history, counts: counts)
      case .changes: ChangesView(history: history, counts: counts)
      case .longRun: LongRunView(history: history, counts: counts)
      case .added: AddedView(history: history, counts: counts)
      }
    }
  }

  private var picker: some View {
    Picker("Report", selection: $selected.showing { Report.validRaw($0, fallback: .top) }) {
      Text("Top").tag(Report.top.rawValue)
      Text("By Year").tag(Report.years.rawValue)
      Text("By Month").tag(Report.months.rawValue)
      Text("On This Date").tag(Report.onThisDate.rawValue)
      Text("Over Time").tag(Report.overTime.rawValue)
      Text("Grid").tag(Report.monthGrid.rawValue)
      Text("To Date").tag(Report.yearToDate.rawValue)
      Text("Calendar").tag(Report.calendar.rawValue)
      Text("Changes").tag(Report.changes.rawValue)
      Text("Drift").tag(Report.longRun.rawValue)
      Text("Added").tag(Report.added.rawValue)
    }
  }
}
