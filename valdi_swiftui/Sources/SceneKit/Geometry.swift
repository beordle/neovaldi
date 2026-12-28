import UIKit

public enum SCNGeometryPrimitiveType: Int, Sendable { case triangles, line = 2 }

/// The positions, normals, colors or texture coordinates of the corners.
public class SCNGeometrySource: NSObject {
    public struct Semantic: Hashable, Sendable, RawRepresentable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let vertex = Semantic(rawValue: "kGeometrySourceSemanticVertex"), normal = Semantic(rawValue: "kGeometrySourceSemanticNormal")
        public static let color = Semantic(rawValue: "kGeometrySourceSemanticColor"), texcoord = Semantic(rawValue: "kGeometrySourceSemanticTexcoord")
    }
    public let data: Data, semantic: Semantic
    public let vectorCount, componentsPerVector, dataOffset, dataStride: Int

    public init(data: Data, semantic: Semantic, vectorCount: Int, usesFloatComponents floatComponents: Bool, componentsPerVector: Int,
                bytesPerComponent: Int, dataOffset offset: Int, dataStride stride: Int) {
        precondition(floatComponents && bytesPerComponent == 4, "The components are floats of four bytes")
        precondition(vectorCount == 0 || offset + (vectorCount - 1) * stride + componentsPerVector * 4 <= data.count, "The data is too short")
        self.data = data
        self.semantic = semantic
        self.vectorCount = vectorCount
        self.componentsPerVector = componentsPerVector
        dataOffset = offset
        dataStride = stride
    }
    private convenience init<Vector>(_ vectors: [Vector], _ semantic: Semantic, _ components: Int) {
        self.init(data: vectors.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: semantic, vectorCount: vectors.count, usesFloatComponents: true,
                  componentsPerVector: components, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<Vector>.stride)
    }
    public convenience init(vertices: [SCNVector3]) { self.init(vertices, .vertex, 3) }
    public convenience init(normals: [SCNVector3]) { self.init(normals, .normal, 3) }
    public convenience init(textureCoordinates: [CGPoint]) { self.init(textureCoordinates.map { SIMD2(Float($0.x), Float($0.y)) }, .texcoord, 2) }

    /// Reads vectors; what a vector does not have is taken from `rest`.
    func read<T>(_ body: ((Int, _ rest: SIMD4<Float>) -> SIMD4<Float>) -> T) -> T {
        data.withUnsafeBytes { bytes in
            body { index, rest in
                var vector = rest
                for component in 0..<componentsPerVector {
                    vector[component] = bytes.loadUnaligned(fromByteOffset: dataOffset + index * dataStride + component * 4, as: Float.self)
                }
                return vector
            }
        }
    }
}

/// How the corners make triangles or lines.
public class SCNGeometryElement: NSObject {
    let indices: [UInt32]
    public let primitiveType: SCNGeometryPrimitiveType, primitiveCount: Int
    var cornersPerPrimitive: Int { primitiveType == .line ? 2 : 3 }
    public init(data: Data?, primitiveType: SCNGeometryPrimitiveType, primitiveCount: Int, bytesPerIndex: Int) {
        self.primitiveType = primitiveType
        self.primitiveCount = primitiveCount
        let count = primitiveCount * (primitiveType == .line ? 2 : 3)
        // Without indices the corners are taken as they come.
        guard let data else {
            indices = (0..<UInt32(count)).map { $0 }
            return
        }
        precondition(count * bytesPerIndex <= data.count, "The data is too short")
        indices = data.withUnsafeBytes { bytes in
            (0..<count).map {
                switch bytesPerIndex {
                case 1: return UInt32(bytes[$0])
                case 2: return UInt32(bytes.loadUnaligned(fromByteOffset: $0 * 2, as: UInt16.self))
                default: return bytes.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self)
                }
            }
        }
    }
    public init<IndexType: FixedWidthInteger>(indices: [IndexType], primitiveType: SCNGeometryPrimitiveType) {
        self.primitiveType = primitiveType
        primitiveCount = indices.count / (primitiveType == .line ? 2 : 3)
        self.indices = indices.map { UInt32($0) }
    }
    /// The part of the primitives that is drawn; all of them unless it is set.
    public var primitiveRange = NSRange(location: NSNotFound, length: 0) { didSet { if primitiveRange != oldValue { SceneChanges.note() } } }
    var shown: Range<Int> {
        guard primitiveRange.location != NSNotFound else { return 0..<primitiveCount }
        return max(0, primitiveRange.location)..<max(0, primitiveRange.location, min(primitiveCount, primitiveRange.location + primitiveRange.length))
    }
}

/// Something that the renderer has a copy of, under a number.
final class RendererThing: @unchecked Sendable {
    let id = SceneChanges.newID()
    private var generation = 0
    /// Whether the renderer has yet to be given it.
    @MainActor func isMissing() -> Bool {
        defer { generation = UIDisplay._generation }
        return generation != UIDisplay._generation
    }
    deinit { Dropped.add(id) }
}
/// The numbers of what is gone: things may go on any thread.
enum Dropped {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var ids: [UInt32] = []
    static func add(_ id: UInt32) { lock.withLock { ids.append(id) } }
    static func take() -> [UInt32] {
        lock.withLock {
            defer { ids = [] }
            return ids
        }
    }
}

/// The shape of a geometry: copies share it.
final class Shape3D: @unchecked Sendable {
    let sources: [SCNGeometrySource], elements: [SCNGeometryElement]
    /// Where each element's indices start among all of them.
    let starts: [Int]
    let bounds: (low: SIMD3<Float>, high: SIMD3<Float>)?
    let onRenderer = RendererThing()

    init(_ sources: [SCNGeometrySource], _ elements: [SCNGeometryElement]) {
        self.sources = sources
        self.elements = elements
        var starts: [Int] = [], count = 0
        for element in elements {
            starts.append(count)
            count += element.indices.count
        }
        self.starts = starts
        let positions = sources.first { $0.semantic == .vertex }
        bounds = positions.flatMap { positions in
            guard positions.vectorCount > 0 else { return nil }
            return positions.read { at in
                var low = SIMD3<Float>(repeating: .infinity), high = -low
                for index in 0..<positions.vectorCount {
                    let p = at(index, .zero)
                    low = simd_min(low, SIMD3(p.x, p.y, p.z))
                    high = simd_max(high, SIMD3(p.x, p.y, p.z))
                }
                return (low, high)
            }
        }
    }

    func source(_ semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource? { sources.first { $0.semantic == semantic } }

    /// The corners in the renderer's layout.
    func corners() -> [UInt8] {
        let count = source(.vertex)?.vectorCount ?? 0
        return [UInt8](unsafeUninitializedCapacity: count * 36) { bytes, size in
            let bytes = UnsafeMutableRawBufferPointer(bytes)
            func fill(_ semantic: SCNGeometrySource.Semantic, _ rest: SIMD4<Float>, _ store: (Int, SIMD4<Float>) -> Void) {
                guard let source = source(semantic), source.vectorCount >= count else {
                    for index in 0..<count { store(index * 36, rest) }
                    return
                }
                source.read { at in for index in 0..<count { store(index * 36, at(index, rest)) } }
            }
            func store(_ values: SIMD4<Float>, _ components: Int, _ place: Int) {
                for component in 0..<components { bytes.storeBytes(of: values[component], toByteOffset: place + component * 4, as: Float.self) }
            }
            fill(.vertex, .zero) { store($1, 3, $0) }
            fill(.normal, SIMD4(0, 1, 0, 0)) { store($1, 3, $0 + 12) }
            fill(.color, .one) { place, color in
                for component in 0..<4 { bytes[place + 24 + component] = UInt8(max(0, min(255, (color[component] * 255).rounded()))) }
            }
            fill(.texcoord, .zero) { store($1, 2, $0 + 28) }
            size = count * 36
        }
    }

    /// Where a ray (its direction is not a unit's) meets the triangles, nearest or not.
    func hits(from origin: SIMD3<Float>, along direction: SIMD3<Float>, cullsBackFaces: Bool) -> [(distance: Float, element: Int, face: Int, normal: SIMD3<Float>)] {
        guard let positions = source(.vertex), boxHit(from: origin, along: direction) != nil else { return [] }
        return positions.read { at in
            func corner(_ index: UInt32) -> SIMD3<Float> {
                let p = at(Int(index), .zero)
                return SIMD3(p.x, p.y, p.z)
            }
            var hits: [(distance: Float, element: Int, face: Int, normal: SIMD3<Float>)] = []
            for (number, element) in elements.enumerated() where element.primitiveType == .triangles {
                for face in element.shown {
                    let a = corner(element.indices[face * 3])
                    let ab = corner(element.indices[face * 3 + 1]) - a, ac = corner(element.indices[face * 3 + 2]) - a
                    let p = cross(direction, ac), determinant = dot(ab, p)
                    if cullsBackFaces ? determinant <= 0 : determinant == 0 { continue }
                    let toOrigin = origin - a, u = dot(toOrigin, p) / determinant
                    guard u >= 0, u <= 1 else { continue }
                    let q = cross(toOrigin, ab), v = dot(direction, q) / determinant, distance = dot(ac, q) / determinant
                    guard v >= 0, u + v <= 1, distance >= 0 else { continue }
                    hits.append((distance, number, face, normalize(cross(ab, ac))))
                }
            }
            return hits
        }
    }
    /// Where the ray enters the box around the shape, and through which side; at its origin if that is within.
    func boxHit(from origin: SIMD3<Float>, along direction: SIMD3<Float>) -> (distance: Float, normal: SIMD3<Float>)? {
        guard let bounds else { return nil }
        var near: Float = 0, far = Float.infinity, normal = SIMD3<Float>.zero
        for axis in 0..<3 {
            if direction[axis] == 0 {
                if origin[axis] < bounds.low[axis] || origin[axis] > bounds.high[axis] { return nil }
                continue
            }
            let a = (bounds.low[axis] - origin[axis]) / direction[axis], b = (bounds.high[axis] - origin[axis]) / direction[axis]
            if min(a, b) > near {
                near = min(a, b)
                normal = .zero
                normal[axis] = direction[axis] > 0 ? -1 : 1
            }
            far = min(far, max(a, b))
        }
        return near <= far ? (near, normal) : nil
    }
}
func simd_min(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { SIMD3(min(a.x, b.x), min(a.y, b.y), min(a.z, b.z)) }
func simd_max(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { SIMD3(max(a.x, b.x), max(a.y, b.y), max(a.z, b.z)) }

open class SCNGeometry: NSObject, NSCopying {
    private(set) var shape: Shape3D
    /// For a geometry that is made of what is set on it: makes its shape again.
    func setShape(_ parts: [Surface]) {
        shape = Shape3D(parts)
        SceneChanges.note()
    }
    public convenience init(sources: [SCNGeometrySource], elements: [SCNGeometryElement]?) { self.init(Shape3D(sources, elements ?? [])) }
    init(_ shape: Shape3D) { self.shape = shape }

    public var name: String?
    /// The elements take them in turn.
    public var materials = [SCNMaterial()] { didSet { SceneChanges.note() } }
    public var firstMaterial: SCNMaterial? {
        get { materials.first }
        set { materials = (newValue.map { [$0] } ?? []) + materials.dropFirst() }
    }
    public var elements: [SCNGeometryElement] { shape.elements }
    public var sources: [SCNGeometrySource] { shape.sources }

    open func copy(with zone: NSZone? = nil) -> Any {
        let copy = SCNGeometry(shape)
        copy.name = name
        copy.materials = materials
        return copy
    }
}
