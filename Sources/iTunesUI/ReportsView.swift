//
//  ReportsView.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import SwiftUI
import iTunesArchive

/// The reports of an archive, one at a time.
struct ReportsView: View {
  /// What a report is called and stored as.
  enum Report: String, CaseIterable {
    case top
    case summary
    case years
    case months
    case onThisDate
    case overTime
    case monthGrid
    case yearToDate
    case calendar
    case changes
    case longRun
    case fading
    case returns
    case quiet
    case dayChance
    case sessions
    case order
    case follows
    case dayEnds
    case nextMonth
    case newOrOld
    case added
  }

  /// This is per window, so it is `@SceneStorage`, and it is stored as its raw value.
  @SceneStorage("reports.selected") private var selected = Report.top.rawValue

  let reader: any ArchiveReading
  let counts: ArchiveCounts?
  /// The listening history, which the reports that use it share.
  @State private var history: ListeningHistoryStore

  init(reader: any ArchiveReading, counts: ArchiveCounts? = nil) {
    self.reader = reader
    self.counts = counts
    _history = State(initialValue: ListeningHistoryStore(reader: reader))
  }

  var body: some View {
    VStack(spacing: 8) {
      // The reports are side by side when they fit, and a menu when the window is narrow.
      ViewThatFits(in: .horizontal) {
        picker.pickerStyle(.segmented)
        picker.pickerStyle(.menu)
      }
      .labelsHidden()
      switch Report(rawValue: selected) ?? .top {
      case .top: TopListView(reader: reader, history: history, counts: counts)
      case .summary: SummaryView(reader: reader, history: history, counts: counts)
      case .years: PlaysPerYearView(reader: reader, history: history, counts: counts)
      case .months: PlaysByMonthView(reader: reader, history: history, counts: counts)
      case .onThisDate: OnThisDateView(history: history, counts: counts)
      case .overTime: OverTimeView(history: history, counts: counts)
      case .monthGrid: MonthGridView(history: history, counts: counts)
      case .yearToDate: YearToDateView(history: history, counts: counts)
      case .calendar: YearCalendarView(history: history, counts: counts)
      case .changes: ChangesView(history: history, counts: counts)
      case .longRun: LongRunView(history: history, counts: counts)
      case .fading: FadingView(history: history, counts: counts)
      case .returns: ReturnsView(history: history, counts: counts)
      case .quiet: QuietView(history: history, counts: counts)
      case .dayChance: DayChanceView(history: history, counts: counts)
      case .sessions: SessionsView(history: history, counts: counts)
      case .order: OrderView(history: history, counts: counts)
      case .follows: FollowsView(history: history, counts: counts)
      case .dayEnds: DayEndsView(history: history, counts: counts)
      case .nextMonth: NextMonthView(history: history, counts: counts)
      case .newOrOld: NewOrOldView(history: history, counts: counts)
      case .added: AddedView(history: history, counts: counts)
      }
    }
  }

  private var picker: some View {
    Picker(selection: $selected.showing { Report.validRaw($0, fallback: .top) }) {
      ForEach(Report.allCases, id: \.self) { Text($0.name).tag($0.rawValue) }
    } label: {
      Text("Report", bundle: #bundle, comment: "The label of the picker of the report shown.")
    }
  }
}

extension ReportsView.Report {
  /// The name of the report in the picker.
  var name: LocalizedStringResource {
    switch self {
    case .top:
      LocalizedStringResource(
        "Top", bundle: #bundle, comment: "The name of the report of the most played.")
    case .summary:
      LocalizedStringResource(
        "Summary", bundle: #bundle,
        comment:
          "The name of the report of the plays, play time and most played of all time, a year or a month."
      )
    case .years:
      LocalizedStringResource(
        "By Year", bundle: #bundle, comment: "The name of the report of the plays of each year.")
    case .months:
      LocalizedStringResource(
        "By Month", bundle: #bundle,
        comment: "The name of the report of the plays of each month of a year.")
    case .onThisDate:
      LocalizedStringResource(
        "On This Date", bundle: #bundle,
        comment: "The name of the report of what was played on a date in each year.")
    case .overTime:
      LocalizedStringResource(
        "Over Time", bundle: #bundle,
        comment: "The name of the report of the places of the most played in each period.")
    case .monthGrid:
      LocalizedStringResource(
        "Grid", bundle: #bundle,
        comment: "The name of the report of a grid of the plays of the most played in each month.")
    case .yearToDate:
      LocalizedStringResource(
        "To Date", bundle: #bundle,
        comment: "The name of the report of the plays of each year through a day.")
    case .calendar:
      LocalizedStringResource(
        "Calendar", bundle: #bundle,
        comment: "The name of the report of the plays of each day of a year.")
    case .changes:
      LocalizedStringResource(
        "Changes", bundle: #bundle,
        comment: "The name of the report of what was played more and less lately.")
    case .longRun:
      LocalizedStringResource(
        "Drift", bundle: #bundle,
        comment: "The name of the report of what you drifted away from and toward over the years.")
    case .fading:
      LocalizedStringResource(
        "Fading", bundle: #bundle,
        comment: "The name of the report of how fast albums fade after they are added.")
    case .quiet:
      LocalizedStringResource(
        "Falling Quiet", bundle: #bundle,
        comment: "The name of the report of how long albums are played before they go quiet.")
    case .returns:
      LocalizedStringResource(
        "Going Back", bundle: #bundle,
        comment:
          "The name of the report of which albums are gone back to again and again, which stay, and which peaked once."
      )
    case .dayChance:
      LocalizedStringResource(
        "Chance", bundle: #bundle,
        comment:
          "The name of the report of how likely a day is to have a play of each artist or album.")
    case .sessions:
      LocalizedStringResource(
        "Sessions", bundle: #bundle,
        comment: "The name of the report of the sessions of songs played one after another.")
    case .order:
      LocalizedStringResource(
        "In Order", bundle: #bundle,
        comment:
          "The name of the report of which albums are played in order and which are shuffled.")
    case .follows:
      LocalizedStringResource(
        "What Follows", bundle: #bundle,
        comment:
          "The name of the report of which artist or album tends to be played right after another.")
    case .dayEnds:
      LocalizedStringResource(
        "First and Last", bundle: #bundle,
        comment: "The name of the report of the artists or albums that start and end a day.")
    case .nextMonth:
      LocalizedStringResource(
        "Next Month", bundle: #bundle,
        comment:
          "The name of the report of the chance that each artist or album is played in the month after the last whole month."
      )
    case .newOrOld:
      LocalizedStringResource(
        "New or Old", bundle: #bundle,
        comment:
          "The name of the report of whether the plays of each year are of songs added lately or long ago."
      )
    case .added:
      LocalizedStringResource(
        "Added", bundle: #bundle,
        comment: "The name of the report of the songs added to the library.")
    }
  }
}
