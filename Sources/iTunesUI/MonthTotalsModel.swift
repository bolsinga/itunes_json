//
//  MonthTotalsModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/1/27.
//

import Observation
import iTunesArchive

/// The plays and play time of a year and each of its months, which the archive counts.
@Observable
@MainActor
final class MonthTotalsModel {
  private(set) var totals: MonthTotals?
  private(set) var failure: String?

  private let reader: any ArchiveReading
  /// The number of the last call of `load`. A call that is not the last does not show its result.
  @ObservationIgnored private var latest = 0

  init(reader: any ArchiveReading) {
    self.reader = reader
  }

  /// Shows the totals of `year`, or none for 0, which is no year.
  func load(year: Int) async {
    latest += 1
    let call = latest
    guard year != 0 else {
      totals = nil
      return
    }
    do {
      let whole = try await reader.plays(in: year, month: nil)
      var months = [PeriodPlays]()
      for month in 1...12 { months.append(try await reader.plays(in: year, month: month)) }
      guard call == latest else { return }
      totals = MonthTotals(year: whole, months: months)
      failure = nil
    } catch is CancellationError {
      return
    } catch {
      guard call == latest else { return }
      failure = String(describing: error)
    }
  }
}
