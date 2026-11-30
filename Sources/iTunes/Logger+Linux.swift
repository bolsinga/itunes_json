//
//  Logger+Linux.swift
//
//
//  Created by Greg Bolsinga on 11/30/26.
//

#if !canImport(os)
  import Logging

  /// Stands in for `os.Logger` where there is no `os` module, so call sites are the same on every
  /// platform. Messages are written with swift-log.
  public struct Logger: Sendable {
    private let logger: Logging.Logger

    public init(subsystem: String, category: String) {
      self.logger = Logging.Logger(label: "\(subsystem).\(category)")
    }

    public func debug(_ message: LogMessage) { logger.debug("\(message.text)") }
    public func info(_ message: LogMessage) { logger.info("\(message.text)") }
    public func error(_ message: LogMessage) { logger.error("\(message.text)") }
  }

  /// The same as `os.OSLogPrivacy`. Every message is written as is, so it has no effect here.
  public enum LogPrivacy: Sendable {
    case `public`
    case `private`
    case auto
  }

  /// Takes the place of `OSLogMessage`, so interpolations with `privacy:` still compile.
  public struct LogMessage: ExpressibleByStringInterpolation, Sendable {
    public struct StringInterpolation: StringInterpolationProtocol {
      fileprivate var text = ""

      public init(literalCapacity: Int, interpolationCount: Int) {
        text.reserveCapacity(literalCapacity)
      }

      public mutating func appendLiteral(_ literal: String) {
        text += literal
      }

      public mutating func appendInterpolation<T>(
        _ value: @autoclosure () -> T, privacy: LogPrivacy = .auto
      ) {
        text += String(describing: value())
      }
    }

    fileprivate let text: String

    public init(stringLiteral value: String) {
      self.text = value
    }

    public init(stringInterpolation: StringInterpolation) {
      self.text = stringInterpolation.text
    }
  }
#endif
