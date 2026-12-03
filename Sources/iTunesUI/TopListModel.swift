//
//  TopListModel.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/2/26.
//

import Observation
import iTunesArchive

/// The ranked items of an archive for a selection, and the years there are plays in.
@Observable
@MainActor
public final class TopListModel {
  public private(set) var items: [RankedItem] = []
  public private(set) var years: [Int] = []
  public private(set) var failure: String?

  private let reader: any ArchiveReading

  public init(reader: any ArchiveReading) {
    self.reader = reader
  }

  /// Reads the years and then the items. Returns the selection with a year that has no plays
  /// replaced by all time, and shows the items of that one.
  @discardableResult
  public func load(_ selection: TopListSelection) async -> TopListSelection {
    do {
      let years = try await reader.playYears()
      let valid = selection.valid(in: years)
      let items = try await reader.top(
        valid.subject, by: valid.measure, in: valid.period, limit: valid.limit)
      self.years = years
      self.items = items
      failure = nil
      return valid
    } catch is CancellationError {
      return selection
    } catch {
      failure = String(describing: error)
      return selection
    }
  }
}
