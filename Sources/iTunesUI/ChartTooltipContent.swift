//
//  ChartTooltipContent.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import SwiftUI

/// What a tooltip of a chart says: a title and the lines under it.
struct ChartTooltipContent: Equatable {
  var title: String
  var lines: [String]
}
