//
//  Binding+Showing.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/7/26.
//

import SwiftUI

extension Binding {
  /// The same binding, reading a value that does not fit as `valid` says. A `Picker` logs when its
  /// selection has no tag, and a value that `@SceneStorage` kept from another version or archive
  /// may not have one. What is stored is not changed until something is selected.
  ///
  /// A binding is read and written on the main actor, and is not `Sendable`, so this is on it, and
  /// the closures of the new binding are as well.
  @MainActor
  func showing(_ valid: @escaping @MainActor (Value) -> Value) -> Binding<Value> {
    Binding(get: { valid(wrappedValue) }, set: { wrappedValue = $0 })
  }
}

extension RawRepresentable where RawValue == String {
  /// The raw value of `rawValue` if it is one of the cases, and of `fallback` if not.
  static func validRaw(_ rawValue: String, fallback: Self) -> String {
    (Self(rawValue: rawValue) ?? fallback).rawValue
  }
}
