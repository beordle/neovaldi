import SwiftUI

/// Shapes, paint, effects, a canvas, symbols and glass.
struct DrawingGallery: View {
    @State private var amount = 0.5
    @State private var isOn = false
    @State private var bounces = 0
    @Namespace private var glass

    var body: some View {
        NavigationStack {
            List {
                Section("Shapes") { shapes }
                Section("Paint") { paint }
                Section("Effects") {
                    Slider(value: $amount).accessibilityIdentifier("amount")
                    effects
                }
                Section("Canvas") { canvas }
                Section("Symbols") { symbols }
                Section("Glass") { glasses }
            }
            .navigationTitle("Drawing")
        }
    }

    private func tile(_ name: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 4) { content().frame(width: 60, height: 60); Text(verbatim: name).font(.caption2).foregroundStyle(.secondary) }.frame(maxWidth: .infinity)
    }
    private var star: Path {
        Path { path in
            for index in 0..<10 {
                let angle = Double(index) * .pi / 5 - .pi / 2, radius = index % 2 == 0 ? 30.0 : 13
                let point = CGPoint(x: 30 + cos(angle) * radius, y: 30 + sin(angle) * radius)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
    }

    @ViewBuilder private var shapes: some View {
        HStack {
            tile("uneven") { UnevenRoundedRectangle(topLeadingRadius: 24, bottomTrailingRadius: 24).fill(.blue) }
            tile("subtracting") { Circle().subtracting(Circle().offset(x: 18)).fill(.indigo) }
            tile("union") { Rectangle().scale(0.6).union(Capsule().scale(x: 1, y: 0.4)).fill(.teal) }
            tile("trim") { Circle().trim(from: 0, to: amount).stroke(.orange, style: StrokeStyle(lineWidth: 6, lineCap: .round)).padding(4) }
        }
        HStack {
            tile("concentric") {
                ZStack { RoundedRectangle(cornerRadius: 20).fill(.fill); ConcentricRectangle().fill(.green).padding(8) }.containerShape(.rect(cornerRadius: 20))
            }
            tile("fill, stroke") { Circle().fill(.yellow).strokeBorder(.orange, lineWidth: 5) }
            tile("miter") { star.stroke(.pink, style: StrokeStyle(lineWidth: 3, lineJoin: .miter)) }
            tile("dashed") { RoundedRectangle(cornerRadius: 12).strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6, 4])) }
        }
    }

    @ViewBuilder private var paint: some View {
        HStack {
            tile("radial") { Rectangle().fill(.radialGradient(colors: [.yellow, .red], center: .topLeading, startRadius: 4, endRadius: 70)) }
            tile("elliptical") { Ellipse().fill(.ellipticalGradient(colors: [.white, .blue])) }
            tile("conic") { Circle().fill(.conicGradient(colors: [.red, .yellow, .green, .blue, .purple, .red], center: .center)) }
            tile("mesh") {
                MeshGradient(width: 3, height: 3, points: [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.7, 0.3], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
                             colors: [.purple, .indigo, .blue, .pink, .orange, .teal, .red, .yellow, .green]).clipShape(.rect(cornerRadius: 12))
            }
        }
        HStack {
            tile("inner shadow") { Circle().fill(.gray.shadow(.inner(radius: 6, y: 4))) }
            tile("shadow of lines") { Image(systemName: "star").font(.largeTitle).foregroundStyle(.orange).shadow(radius: 3, y: 3) }
            tile("letters") { Text(verbatim: "Aa").font(.largeTitle.bold()).foregroundStyle(.teal.shadow(.inner(radius: 2, y: 2)).shadow(.drop(radius: 3, y: 3))) }
            tile("drop shadow") { Circle().fill(.blue.gradient.shadow(.drop(radius: 6, y: 4))).padding(6) }
            tile("levels") { VStack(spacing: 2) { Rectangle().fill(.primary); Rectangle().fill(.secondary); Rectangle().fill(.tertiary); Rectangle().fill(.quaternary) }.foregroundStyle(.blue) }
            tile("mix") { HStack(spacing: 0) { ForEach(0..<6) { Color.blue.mix(with: .yellow, by: Double($0) / 5) } } }
        }
        Text(verbatim: "A gradient along the text").font(.title2.weight(.bold)).foregroundStyle(.linearGradient(colors: [.pink, .orange, .yellow], startPoint: .leading, endPoint: .trailing))
    }

    /// Something with several colors, a text and a symbol.
    private var sample: some View {
        ZStack { LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom); Image(systemName: "star.fill").foregroundStyle(.yellow) }.clipShape(.rect(cornerRadius: 12))
    }
    @ViewBuilder private var effects: some View {
        HStack {
            tile("saturation") { sample.saturation(amount * 2) }
            tile("hue") { sample.hueRotation(.degrees(amount * 360)) }
            tile("invert") { sample.colorInvert() }
            tile("contrast") { sample.contrast(amount * 2) }
        }
        HStack {
            tile("blur") { sample.blur(radius: amount * 8) }
            tile("mask") { sample.mask { star } }
            tile("multiply") { ZStack { Color.yellow.padding(.trailing, 20); Color.cyan.padding(.leading, 20).blendMode(.multiply) }.compositingGroup() }
            tile("in space") { sample.rotation3DEffect(.degrees(amount * 180), axis: (x: 0, y: 1, z: 0)) }
        }
        VStack(alignment: .leading) { Text(verbatim: "A title that is not there yet").font(.headline); Text(verbatim: "And what it is about, which takes a line more than that.") }.redacted(reason: isOn ? .placeholder : [])
        Toggle("Placeholder", isOn: $isOn).accessibilityIdentifier("placeholder")
    }

    private var canvas: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [.indigo, .black]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.drawLayer { layer in
                layer.addFilter(.alphaThreshold(min: 0.5, color: .orange))
                layer.addFilter(.blur(radius: 8))
                layer.drawLayer { drops in
                    drops.fill(Path(ellipseIn: CGRect(x: 40, y: 40, width: 50, height: 50)), with: .color(.black))
                    drops.fill(Path(ellipseIn: CGRect(x: 60 + amount * 60, y: 45, width: 40, height: 40)), with: .color(.black))
                }
            }
            for index in 0..<5 {
                guard let symbol = context.resolveSymbol(id: 0) else { return }
                var copy = context
                copy.translateBy(x: size.width - 100 + CGFloat(index) * 18, y: 30)
                copy.rotate(by: .degrees(Double(index) * 20))
                copy.opacity = 1 - Double(index) * 0.18
                copy.draw(symbol, at: .zero)
            }
            context.draw(Text(verbatim: "Canvas").font(.headline).foregroundStyle(.white), at: CGPoint(x: 12, y: 12), anchor: .topLeading)
        } symbols: {
            Image(systemName: "heart.fill").foregroundStyle(.pink).tag(0)
        }
        .frame(height: 130).clipShape(.rect(cornerRadius: 16)).accessibilityLabel("Canvas").accessibilityIdentifier("canvas")
    }

    @ViewBuilder private var symbols: some View {
        HStack {
            tile("palette") { Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .green) }
            tile("hierarchical") { Image(systemName: "xmark.circle.fill").symbolRenderingMode(.hierarchical).foregroundStyle(.blue) }
            tile("multicolor") { Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor) }
            tile("variable") { Image(systemName: "wifi", variableValue: amount) }
        }
        .font(.largeTitle)
        HStack {
            tile("bounce") { Image(systemName: "star.fill").foregroundStyle(.yellow).symbolEffect(.bounce, value: bounces) }
            tile("wiggle") { Image(systemName: "bolt.fill").foregroundStyle(.orange).symbolEffect(.wiggle, value: bounces) }
            tile("pulse") { Image(systemName: "waveform").symbolEffect(.pulse, isActive: isOn) }
            tile("variable color") { Image(systemName: "wifi").symbolEffect(.variableColor, isActive: isOn) }
        }
        .font(.largeTitle)
        HStack {
            tile("by layer") { Image(systemName: "plus.circle").foregroundStyle(.teal).symbolEffect(.bounce.byLayer, value: bounces) }
            tile("draw") { Image(systemName: "checkmark.rectangle").foregroundStyle(.green).symbolEffect(.drawOff.individually, isActive: bounces % 2 == 1) }
            tile("replace") { Image(systemName: bounces % 2 == 0 ? "bell" : "bell.slash").contentTransition(.symbolEffect(.replace)) }
            tile("iterative") { Image(systemName: "wifi").symbolEffect(.variableColor.iterative.reversing, isActive: isOn) }
        }
        .font(.largeTitle)
        Button("Move the symbols") { withAnimation { bounces += 1 } }.accessibilityIdentifier("bounce")
    }

    private var glasses: some View {
        ZStack {
            LinearGradient(colors: [.orange, .pink, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
            GlassEffectContainer(spacing: 24) {
                HStack(spacing: isOn ? 6 : 16) {
                    Button { withAnimation(.bouncy) { isOn.toggle() } } label: { Image(systemName: "plus").frame(width: 52, height: 52) }
                        .glassEffect(.regular.interactive()).glassEffectID("plus", in: glass).accessibilityLabel("Open").accessibilityIdentifier("open")
                    if isOn {
                        ForEach(["heart", "star"], id: \.self) { name in
                            Image(systemName: name).frame(width: 52, height: 52).glassEffect().glassEffectID(name, in: glass)
                        }
                    }
                }
                .buttonStyle(.plain).font(.title2)
            }
        }
        .frame(height: 130).clipShape(.rect(cornerRadius: 16))
    }
}
