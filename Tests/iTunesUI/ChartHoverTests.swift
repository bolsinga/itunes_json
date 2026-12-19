//
//  ChartHoverTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import Foundation
import Testing

@testable import iTunesArchive
@testable import iTunesUI

@MainActor
struct ChartHoverTests {
  private let container = CGSize(width: 400, height: 300)
  private let size = CGSize(width: 100, height: 40)

  @Test func theTooltipIsAboveThePointAndOnItsRight() {
    let center = PlacedTooltip.center(
      anchor: CGPoint(x: 100, y: 200), size: size, container: container)
    #expect(center.x == 100 + PlacedTooltip.gap + 50)
    #expect(center.y == 200 - PlacedTooltip.gap - 20)
  }

  @Test func theTooltipIsOnTheLeftNearTheRightOfTheContainer() {
    let center = PlacedTooltip.center(
      anchor: CGPoint(x: 300, y: 200), size: size, container: container)
    #expect(center.x == 300 - PlacedTooltip.gap - 50)
  }

  @Test func theTooltipStaysInTheContainer() {
    // Near the top it is moved down, and near the left, with no room on its left, it is moved right.
    let top = PlacedTooltip.center(anchor: CGPoint(x: 100, y: 5), size: size, container: container)
    #expect(top.y == 20)
    let left = PlacedTooltip.center(
      anchor: CGPoint(x: 390, y: 100), size: CGSize(width: 500, height: 40), container: container)
    #expect(left.x == 250)
    let right = PlacedTooltip.center(
      anchor: CGPoint(x: 350, y: 100), size: size, container: CGSize(width: 380, height: 300))
    #expect(right.x == 350 - PlacedTooltip.gap - 50)
  }

  private func year(partial: Int? = nil) -> YearMonths {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return YearMonths(
      year: 2025,
      months: (1...12).map {
        MonthPlays(
          month: $0, start: calendar.date(from: DateComponents(year: 2025, month: $0)) ?? .now,
          plays: $0 * 100)
      }, undated: 0, partialMonth: partial)
  }

  @Test func aMonthSaysItsNameYearAndPlays() {
    let tooltip = PlaysByMonthContent.tooltip(for: "March", in: year(), timeZone: .gmt)
    #expect(tooltip == ChartTooltipContent(title: "March 2025", lines: ["300 plays"]))
  }

  @Test func theMonthThatIsNotOverSaysSo() {
    let tooltip = PlaysByMonthContent.tooltip(
      for: "December", in: year(partial: 12), timeZone: .gmt)
    #expect(tooltip?.lines == ["1,200 plays, so far"])
  }

  @Test func anEstimatedMonthSaysItsDatedAndEstimatedPlays() {
    var estimated = year(partial: 3)
    estimated.isEstimated = true
    estimated.months[2].estimatedPlays = 49.6
    let tooltip = PlaysByMonthContent.tooltip(for: "March", in: estimated, timeZone: .gmt)
    #expect(tooltip?.lines == ["350 plays, so far", "300 dated + 50 estimated"])
  }

  @Test func aNameThatIsNotAMonthSaysNothing() {
    #expect(PlaysByMonthContent.tooltip(for: "Smarch", in: year(), timeZone: .gmt) == nil)
  }

  private let years = [
    YearPlays(year: 2023, plays: 1_200, playTime: 7_200_000, snapshots: 12),
    YearPlays(year: 2024, plays: 900, playTime: 3_600_000, snapshots: 365),
  ]

  @Test func aYearSaysItsPlaysAndPlayTime() {
    let tooltip = PlaysPerYearContent.playsTooltip(for: "2023", in: years)
    #expect(tooltip?.title == "2023")
    #expect(tooltip?.lines.first == "1,200 plays")
    #expect(tooltip?.lines.last?.hasPrefix("Play time: ") == true)
    #expect(PlaysPerYearContent.playsTooltip(for: "2019", in: years) == nil)
  }

  @Test func aYearSaysItsSnapshots() {
    let tooltip = PlaysPerYearContent.snapshotsTooltip(for: "2024", in: years)
    #expect(tooltip == ChartTooltipContent(title: "2024", lines: ["365 snapshots"]))
  }
}
