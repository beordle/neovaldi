import CoreGraphics
import Foundation

// What the functions here take and give, by the names that they have on Apple's systems, where the values of Swift take their place.
public typealias CFIndex = Int
public typealias CFString = String
public typealias CFArray = [Any]
public typealias CFDictionary = [NSAttributedString.Key: Any]
public typealias CFAttributedString = NSAttributedString
public typealias UniChar = UInt16
public typealias CGGlyph = UInt16

/// A part of a text or of a list. In a text it counts characters of UTF-16.
public struct CFRange: Equatable, Sendable {
    public var location: CFIndex, length: CFIndex
    public init() { (location, length) = (0, 0) }
    public init(location: CFIndex, length: CFIndex) { (self.location, self.length) = (location, length) }
}
public func CFRangeMake(_ loc: CFIndex, _ len: CFIndex) -> CFRange { CFRange(location: loc, length: len) }
/// Where something was looked for that is not there.
public let kCFNotFound: CFIndex = -1
