import Charts
import SwiftUI

/// Charts in space: points, rules, planes and surfaces that a finger turns.
struct SpaceGallery: View {
    private struct Bird: Identifiable { var id: Int, kind: String, wing: Double, weight: Double, beak: Double }
    /// Three clouds that lie apart only in space.
    private let birds: [Bird] = ["Gull", "Tern", "Auk"].enumerated().flatMap { kind, name in
        (0..<30).map { index in
            func spread(_ prime: Int) -> Double { Double((index * prime + kind * 31) % 97) / 97 - 0.5 }
            return Bird(id: kind * 100 + index, kind: name, wing: [185, 200, 220][kind] + 22 * spread(41), weight: [3.4, 4.6, 5.6][kind] + 1.2 * spread(67), beak: [38, 52, 44][kind] + 9 * spread(29))
        }
    }
    @State private var pose = Chart3DPose.default
    @State private var isPerspective = false
    @State private var wing: Double?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button("Front") { withAnimation(.easeInOut(duration: 0.6)) { pose = .front } }
                    Button("Top") { withAnimation(.easeInOut(duration: 0.6)) { pose = .top } }
                    Button("Corner") { withAnimation(.easeInOut(duration: 0.6)) { pose = .default } }
                    Toggle("Perspective", isOn: $isPerspective)
                }
                .font(.footnote)
                Text(wing.map { "Wing \(Int($0)) mm" } ?? "Nothing selected").font(.caption)
                points.frame(height: 320)
                Text("By height")
                surface(.heightBased).frame(height: 260)
                Text("By direction")
                surface(.normalBased).frame(height: 260)
                Text("Symbols, a rule and a plane")
                solids.frame(height: 260)
                Text("Two surfaces")
                gradients.frame(height: 260)
            }
            .padding()
        }
    }
    private var points: some View {
        Chart3D(birds) { bird in
            PointMark(x: .value("Wing", bird.wing), y: .value("Weight", bird.weight), z: .value("Beak", bird.beak)).foregroundStyle(by: .value("Kind", bird.kind))
        }
        .chart3DPose($pose)
        .chart3DCameraProjection(isPerspective ? .perspective : .orthographic)
        .chartXAxisLabel("Wing (mm)").chartYAxisLabel("Weight (kg)").chartZAxisLabel("Beak (mm)")
        .chartXScale(domain: 160...240).chartYScale(domain: 2...7).chartZScale(domain: 30...60)
        .chartXSelection(value: $wing)
    }
    private func surface(_ style: BasicChart3DSurfaceStyle) -> some View {
        Chart3D { SurfacePlot(x: "x", y: "y", z: "z") { x, z in let h = hypot(x, z); return sin(h) / h }.foregroundStyle(style) }
            .chartXScale(domain: -10...10).chartZScale(domain: -10...10).chartYScale(domain: -0.25...1)
    }
    private var solids: some View {
        Chart3D {
            ForEach(Array([BasicChart3DSymbolShape.sphere, .cube, .cylinder, .cone].enumerated()), id: \.offset) { index, shape in
                PointMark(x: .value("x", index), y: .value("y", index % 2 + 1), z: .value("z", 1)).symbol(shape).symbolSize(0.14)
                    .foregroundStyle([Color.blue, .orange, .gray, .pink][index]).metalness(index == 2 ? 1 : 0).roughness(index == 0 ? 0.2 : 0.6)
                    .symbolRotation(Rotation3D(angle: .degrees(index == 1 ? 30 : 0), axis: .y))
            }
            RuleMark(x: .value("x", 0.0..<3.0), y: .value("y", 1.5), z: .value("z", 1)).foregroundStyle(.red)
            RectangleMark(x: .value("x", 0.0..<3.0), y: .value("y", 1.5), z: .value("z", 0.0..<2.0)).foregroundStyle(.green.opacity(0.35))
        }
        .chart3DPose(Chart3DPose(azimuth: .degrees(20), inclination: .degrees(25)))
    }
    private var gradients: some View {
        Chart3D {
            SurfacePlot(x: "x", y: "y", z: "z") { x, z in sin(2 * x) * cos(2 * z) * 0.5 }.foregroundStyle(EllipticalGradient(colors: [.yellow, .orange, .purple]))
            SurfacePlot(x: "x", y: "y", z: "z") { x, z in sin(4 * x) * cos(4 * z) * 0.2 - 1 }.foregroundStyle(.gray)
        }
        .chartXScale(domain: -2...2).chartYScale(domain: -1.5...1).chartZScale(domain: -2...2)
        .chart3DCameraProjection(.perspective)
    }
}
