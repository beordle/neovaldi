@_exported import Photos
@_exported import SwiftUI

/// What of the photo library a picker shows.
///
/// A page learns of a file that it is a picture or a video. Photos that move are given to it as pictures that do not, so there are none of them. That something is a
/// screenshot, a panorama or a burst is known to the library alone: a filter by that would let everything through or nothing, so there is none.
public struct PHPickerFilter: Hashable, Sendable {
    enum Kind: Hashable, CaseIterable { case image, video }
    private let kinds: Set<Kind>
    func admits(_ kind: Kind) -> Bool { kinds.contains(kind) }

    public static let images = PHPickerFilter(kinds: [.image]), videos = PHPickerFilter(kinds: [.video]), livePhotos = PHPickerFilter(kinds: [])
    public static func any(of subfilters: [PHPickerFilter]) -> PHPickerFilter { PHPickerFilter(kinds: subfilters.reduce(into: []) { $0.formUnion($1.kinds) }) }
    public static func all(of subfilters: [PHPickerFilter]) -> PHPickerFilter { PHPickerFilter(kinds: subfilters.reduce(into: Set(Kind.allCases)) { $0.formIntersection($1.kinds) }) }
    public static func not(_ filter: PHPickerFilter) -> PHPickerFilter { PHPickerFilter(kinds: Set(Kind.allCases).subtracting(filter.kinds)) }
}

/// How the picker takes what the user selects.
public struct PhotosPickerSelectionBehavior: Hashable, Sendable {
    let isOrdered, isContinuous: Bool
    public static let `default` = Self(isOrdered: false, isContinuous: false)
    /// In the order in which they were selected.
    public static let ordered = Self(isOrdered: true, isContinuous: false)
    /// Each change is told while the picker is still there.
    public static let continuous = Self(isOrdered: false, isContinuous: true)
    public static let continuousAndOrdered = Self(isOrdered: true, isContinuous: true)
}
