//
//  LocalizationTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/20/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

/// The words of the window come from its String Catalog, in a locale (issue #1086).
struct LocalizationTests {
  private let english = Locale(identifier: "en_US")

  @Test func aCountHasThePluralOfItsNumber() {
    #expect(0.formatted(.songs.locale(english)) == "0 songs")
    #expect(1.formatted(.songs.locale(english)) == "1 song")
    #expect(2.formatted(.songs.locale(english)) == "2 songs")
    #expect(1_204.formatted(.songs.locale(english)) == "1,204 songs")
    #expect(1.formatted(.plays.locale(english)) == "1 play")
    #expect(1.formatted(.albums.locale(english)) == "1 album")
    #expect(1.formatted(.newArtists.locale(english)) == "1 new artist")
    #expect(3.formatted(.newArtists.locale(english)) == "3 new artists")
    #expect(1.formatted(.days.locale(english)) == "1 day")
    #expect(12.formatted(.days.locale(english)) == "12 days")
  }

  @Test func musicTimeIsWholeDaysAndHours() {
    #expect((76 * 3_600_000).formatted(.musicTime.locale(english)) == "3 days, 4 hours")
    #expect(3_599_999.formatted(.musicTime.locale(english)) == "0 hours")
  }

  @Test func theNumbersFollowTheLocale() {
    // There is no German in the catalog yet, so the words are English, and the number is German.
    #expect(1_204.formatted(.songs.locale(Locale(identifier: "de_DE"))) == "1.204 songs")
  }

  @Test func theSharedCountsAndWordsHaveTheirPlurals() {
    #expect(1.formatted(.snapshots.locale(english)) == "1 snapshot")
    #expect(1_204.formatted(.snapshots.locale(english)) == "1,204 snapshots")
    #expect(ReportWording.plays(1, soFar: true, locale: english) == "1 play, so far")
    #expect(
      ReportWording.datedAndEstimated(dated: 1_100, estimated: 299.6, locale: english)
        == "1,100 dated + 300 estimated")
    #expect(
      ReportWording.detail(artist: "Artist", album: "Album", locale: english) == "Artist — Album")
    #expect(ReportWording.detail(artist: nil, album: nil, locale: english) == nil)
  }

  @Test func theMonthsAndDaysFollowTheLocale() {
    let german = Locale(identifier: "de_DE")
    #expect(ReportWording.monthName(3, locale: german) == "März")
    #expect(ReportWording.monthAndDay(month: 12, day: 6, locale: english) == "December 6")
    #expect(ReportWording.monthAndDay(month: 12, day: 6, locale: german) == "6. Dezember")
  }

  @Test func theTopTitleHasItsSubjectMeasureAndPeriod() {
    let title = TopListSelection(subject: .album, measure: .playTime, year: 0, limit: 10)
      .title(locale: english)
    #expect(title == "Top 10 albums by play time of all time")
  }

  @Test func aGridOfOneSaysItInTheSingular() {
    func grid(_ rows: Int) -> MonthGrid {
      MonthGrid(
        year: 2025, subject: .artist,
        rows: (0..<rows).map {
          MonthGridRow(
            id: $0, title: "A", artist: nil, totalPlays: 1,
            months: [1] + Array(repeating: 0, count: 11))
        }, monthTotals: Array(repeating: 1, count: 12), undated: 0, partialMonth: nil)
    }
    func title(_ rows: Int) -> String? {
      MonthGridMarkdown(locale: english).format(grid(rows)).split(separator: "\n").first.map(
        String.init)
    }
    #expect(title(1) == "# The most played artist of 2025, by month")
    #expect(title(2) == "# The 2 most played artists of 2025, by month")
  }

  @Test func aMarkdownTableEscapesItsPipes() {
    var table = MarkdownTable(columns: [.init("Name"), .init("Plays", alignment: .trailing)])
    table.append(["AC|DC", "3"])
    #expect(table.lines == ["| Name | Plays |", "|---|---:|", "| AC\\|DC | 3 |"])
  }
}

@MainActor
struct WindowLocalizationTests {
  @Test func theProgressCountsTheSnapshots() {
    let english = Locale(identifier: "en_US")
    #expect(
      ArchiveWindowView.progress(ArchiveProgress(applied: 120, total: 1_800), locale: english)
        == "120 of 1,800 snapshots")
    #expect(
      ArchiveWindowView.progress(ArchiveProgress(applied: 0, total: 1), locale: english)
        == "0 of 1 snapshot")
  }

  @Test func everyReportHasAName() {
    let english = Locale(identifier: "en_US")
    let names = ReportsView.Report.allCases.map {
      var name = $0.name
      name.locale = english
      return String(localized: name)
    }
    #expect(names.first == "Top")
    #expect(names.last == "Added")
    #expect(Set(names).count == ReportsView.Report.allCases.count)
  }
}
