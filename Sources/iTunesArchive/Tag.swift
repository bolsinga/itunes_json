//
//  Tag.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 1/17/25.
//

package struct Tag<Item: Sendable>: Tagged, Sendable {
  package let tag: String
  package let item: Item

  package init(
    tag: String,
    item: Item
  ) {
    self.tag = tag
    self.item = item
  }
}
