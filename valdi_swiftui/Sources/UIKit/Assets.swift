import CoreGraphics

/// A picture of an asset catalog. The names that Xcode, or `compile_assets.py`, makes of a catalog are such.
public struct ImageResource: Hashable, Sendable {
    public let _name: String
    public let _bundle: Bundle
    public init(name: String, bundle: Bundle) { (_name, _bundle) = (name, bundle) }
    var name: String { _name }
    var bundle: Bundle { _bundle }
    public static func == (a: ImageResource, b: ImageResource) -> Bool { a._name == b._name && a._bundle.bundlePath == b._bundle.bundlePath }
    public func hash(into hasher: inout Hasher) { hasher.combine(_name) }
}
/// A color of an asset catalog.
public struct ColorResource: Hashable, Sendable {
    public let _name: String
    public let _bundle: Bundle
    public init(name: String, bundle: Bundle) { (_name, _bundle) = (name, bundle) }
    var name: String { _name }
    var bundle: Bundle { _bundle }
    public static func == (a: ColorResource, b: ColorResource) -> Bool { a._name == b._name && a._bundle.bundlePath == b._bundle.bundlePath }
    public func hash(into hasher: inout Hasher) { hasher.combine(_name) }
}

/// What a bundle has under names: what `tools/compile_assets.py` made of its catalogs, read when the first name is asked for, and the
/// pictures that lie in it by themselves.
public final class _AssetCatalog: @unchecked Sendable {
    /// What a picture is chosen by.
    public struct Surroundings: Hashable, Sendable {
        public var isDark, isContrasted: Bool, scale: CGFloat, isPad: Bool
        public init(isDark: Bool, isContrasted: Bool, scale: CGFloat, isPad: Bool) { (self.isDark, self.isContrasted, self.scale, self.isPad) = (isDark, isContrasted, scale, isPad) }
        public init(_ traits: UITraitCollection) {
            let around = UITraitCollection.current
            func said<T: Equatable>(_ value: T, or other: T, unless nothing: T) -> T { value == nothing ? other : value }
            self.init(isDark: said(traits.userInterfaceStyle, or: around.userInterfaceStyle, unless: .unspecified) == .dark,
                      isContrasted: said(traits.accessibilityContrast, or: around.accessibilityContrast, unless: .unspecified) == .high,
                      scale: said(traits.displayScale, or: around.displayScale, unless: 0),
                      isPad: said(traits.userInterfaceIdiom, or: around.userInterfaceIdiom, unless: .unspecified) == .pad)
        }
    }
    public struct Picture: Sendable { public let image: CGImage, scale: CGFloat, isTemplate: Bool? }

    private struct Index: Decodable {
        struct File: Decodable { let file: String; let width, height: Double; let scale: CGFloat; let vector, dark, contrast: Bool?; let idiom: String? }
        struct Image: Decodable { let files: [File]; let rendering: String? }
        struct Color: Decodable { let color: [Double]?; let system: String?; let dark, contrast: Bool?; let idiom: String? }
        var images: [String: Image] = [:], colors: [String: [Color]] = [:], symbols: [String: String]?
        var accent: String?
    }
    private let folder: String
    private let index: Index
    private let lock = NSLock()
    private var pictures: [String: CGImage] = [:], loose: [String: [Index.File]] = [:], symbols: [String: Symbol] = [:], missing: Set<String> = []

    private init(_ folder: String) {
        self.folder = folder
        let file = folder + "/Assets.catalog/index.json"
        guard let data = FileManager.default.contents(atPath: file) else { index = Index(); return }
        do { index = try JSONDecoder().decode(Index.self, from: data) } catch {
            print("The asset catalog at \(file) cannot be read: \(error)")
            index = Index()
        }
    }
    public static let main = _AssetCatalog(Bundle.main.resourcePath ?? Bundle.main.bundlePath)
    private static let others = Others()
    private final class Others: @unchecked Sendable { let lock = NSLock(); var catalogs: [String: _AssetCatalog] = [:] }
    /// That of the app where no bundle is said.
    public static func of(_ bundle: Bundle?) -> _AssetCatalog {
        guard let bundle, bundle !== Bundle.main else { return main }
        let folder = bundle.resourcePath ?? bundle.bundlePath
        return others.lock.withLock {
            if let known = others.catalogs[folder] { return known }
            let new = _AssetCatalog(folder)
            others.catalogs[folder] = new
            return new
        }
    }

    /// The color that the catalog gives the app for what can be tapped.
    public private(set) lazy var accent: _ColorShades? = index.accent.flatMap(color)

    /// How well something suits: what is made for these surroundings before what is for all, and nil for what is for others.
    private static func rank(dark: Bool?, contrast: Bool?, idiom: String?, _ around: Surroundings) -> Int? {
        if let dark, dark != around.isDark { return nil }
        if contrast == true, !around.isContrasted { return nil }
        if let idiom, idiom != (around.isPad ? "pad" : "phone") { return nil }
        return (idiom == nil ? 0 : 4) + (dark == nil ? 0 : 2) + (contrast == true ? 1 : 0)
    }
    private static func best<T>(_ all: [T], _ rank: (T) -> Int?) -> [T] {
        let ranked = all.compactMap { one in rank(one).map { (one, $0) } }, top = ranked.map(\.1).max()
        return ranked.filter { $0.1 == top }.map(\.0)
    }

    public func color(_ name: String) -> _ColorShades? {
        guard let entries = index.colors[name] else { return nil }
        let isPad = UITraitCollection.current.userInterfaceIdiom == .pad
        func shade(_ isDark: Bool, _ isContrasted: Bool) -> SIMD4<Double> {
            let around = Surroundings(isDark: isDark, isContrasted: isContrasted, scale: 1, isPad: isPad)
            guard let entry = Self.best(entries, { Self.rank(dark: $0.dark, contrast: $0.contrast, idiom: $0.idiom, around) }).first else { return .zero }
            if let system = entry.system { return _SystemColors.all[system]?[isDark: isDark, isContrasted: isContrasted] ?? .zero }
            guard let color = entry.color, color.count == 4 else { return .zero }
            return SIMD4(color[0], color[1], color[2], color[3])
        }
        return _ColorShades(shade(false, false), shade(true, false), contrastedLight: shade(false, true), contrastedDark: shade(true, true))
    }
    /// One that should be there: the log says it if it is not, and it is clear then.
    public func expectedColor(_ name: String) -> _ColorShades {
        if let color = color(name) { return color }
        report("color", name)
        return _ColorShades(.zero)
    }

    public func picture(_ name: String, _ around: Surroundings) -> Picture? {
        let image = index.images[name], files = image?.files ?? lying(name)
        let suitable = Self.best(files) { Self.rank(dark: $0.dark, contrast: $0.contrast, idiom: $0.idiom, around) }
        // One that has the pixels, and of those the smallest; else the one that has the most.
        guard let file = suitable.filter({ $0.vector == true || $0.scale >= around.scale }).min(by: { $0.scale < $1.scale }) ?? suitable.max(by: { $0.scale < $1.scale }) else { return nil }
        let picture = lock.withLock {
            if let known = pictures[file.file] { return known }
            let new = CGImage(_path: folder + "/" + (image == nil ? "" : "Assets.catalog/") + file.file, width: Int(file.width.rounded(.up)), height: Int(file.height.rounded(.up)), isVector: file.vector == true)
            pictures[file.file] = new
            return new
        }
        return Picture(image: picture, scale: file.scale, isTemplate: image?.rendering.map { $0 == "template" })
    }
    public func expectedPicture(_ name: String, _ around: Surroundings) -> Picture? {
        let picture = picture(name, around)
        if picture == nil { report("image", name) }
        return picture
    }
    /// A symbol of the app's own: its drawings, by weight and scale.
    public final class Symbol: Sendable {
        public struct Drawing: Decodable, Sendable {
            public struct Layer: Decodable, Sendable {
                /// How far back it stands, and the color that it has of its own: of the system, or `#rrggbb`.
                public let level: Int?, color: String?
                /// Moves, lines and curves, of which 100 are an em, from the left and from the baseline on.
                public let path: String
            }
            public let width, top, bottom: CGFloat, layers: [Layer]
        }
        /// In the names of a template: `Semibold-M`.
        public let drawings: [String: Drawing]
        fileprivate init(_ drawings: [String: Drawing]) { self.drawings = drawings }
        private static let weights = ["Ultralight", "Thin", "Light", "Regular", "Medium", "Semibold", "Bold", "Heavy", "Black"]
        /// The drawing for a weight, from 0 for the lightest to 8 for the heaviest, and a scale, and how much larger or smaller than drawn it is to be shown.
        public func drawing(weight: Int = 3, scale: Character = "M") -> (drawing: Drawing, factor: CGFloat)? {
            let sizes: [Character: CGFloat] = ["S": 0.8, "M": 1, "L": 1.28]
            for other in [scale] + "MSL".filter({ $0 != scale }) {
                let near = Self.weights.indices.sorted { abs($0 - weight) < abs($1 - weight) }
                guard let drawing = near.lazy.compactMap({ self.drawings["\(Self.weights[$0])-\(other)"] }).first else { continue }
                return (drawing, sizes[scale, default: 1] / sizes[other]!)
            }
            return nil
        }
    }
    public func symbol(_ name: String) -> Symbol? {
        guard let file = index.symbols?[name] else { return nil }
        return lock.withLock {
            if let known = symbols[name] { return known }
            guard let data = FileManager.default.contents(atPath: folder + "/Assets.catalog/" + file), let drawings = try? JSONDecoder().decode([String: Symbol.Drawing].self, from: data) else { return nil }
            let new = Symbol(drawings)
            symbols[name] = new
            return new
        }
    }

    /// The pictures of that name that are files of the bundle: `name.png`, `name@2x.png`, or with the ending said.
    private func lying(_ name: String) -> [Index.File] {
        guard !name.isEmpty else { return [] }
        if let known = lock.withLock({ loose[name] }) { return known }
        let ending = ["png", "jpg", "jpeg", "gif", "webp"].first { name.lowercased().hasSuffix("." + $0) }, stem = ending.map { String(name.dropLast($0.count + 1)) } ?? name
        let files = [1, 2, 3].flatMap { scale in (ending.map { [String(name.suffix($0.count))] } ?? ["png", "jpg"]).compactMap { ending -> Index.File? in
            let file = stem + (scale == 1 ? "" : "@\(scale)x") + "." + ending
            // The host reads it when it shows it: here only its size is of interest.
            guard let data = FileManager.default.contents(atPath: folder + "/" + file), let picture = CGImage(_file: data) else { return nil }
            return Index.File(file: file, width: Double(picture.width), height: Double(picture.height), scale: CGFloat(scale), vector: nil, dark: nil, contrast: nil, idiom: nil)
        } }
        lock.withLock { loose[name] = files }
        return files
    }

    /// Once for each name, in the words of iOS.
    private func report(_ kind: String, _ name: String) {
        guard lock.withLock({ missing.insert(kind + " " + name).inserted }) else { return }
        print("No \(kind) named '\(name)' found in asset catalog for \(folder)")
    }
}
