import CoreGraphics

/// One thing that is drawn: a part of a mesh with a program, a picture and what the program is given.
public struct _MeshDraw: Equatable {
    public struct Options: OptionSet, Sendable {
        public let rawValue: Int32
        public init(rawValue: Int32) { self.rawValue = rawValue }
        public static let lines = Options(rawValue: 1), doubleSided = Options(rawValue: 2)
        public static let writesDepth = Options(rawValue: 4), readsDepth = Options(rawValue: 8)
    }
    public var program, mesh: UInt32
    /// 0 for none.
    public var picture: UInt32
    public var firstIndex, indexCount: Int32
    public var options: Options
    public init(program: UInt32, mesh: UInt32, picture: UInt32, firstIndex: Int, indexCount: Int, options: Options) {
        self.program = program
        self.mesh = mesh
        self.picture = picture
        self.firstIndex = Int32(firstIndex)
        self.indexCount = Int32(indexCount)
        self.options = options
    }
}

/// Draws meshes into pictures on the GPU. Everything has a number that the caller gives it.
@MainActor public protocol _MeshRenderer: AnyObject {
    /// A program in WGSL, with `vertex_main` and `fragment_main`.
    func setProgram(_ id: UInt32, _ source: String)
    /// A corner has 36 bytes: position and normal (three floats each), color (four bytes) and texture coordinates (two floats).
    func setMesh(_ id: UInt32, corners: UnsafeRawBufferPointer, indices: UnsafeRawBufferPointer)
    func setPicture(_ id: UInt32, _ image: CGImage)
    /// Draws the picture `id`, in points. `uniforms` has what is the same for all draws, up to a multiple of 256 bytes,
    /// and then 256 bytes for each.
    func draw(_ id: UInt32, _ size: CGSize, background: SIMD4<Float>, _ draws: [_MeshDraw], uniforms: [UInt8])
    /// Drops a program, a mesh or a picture.
    func drop(_ id: UInt32)
}
