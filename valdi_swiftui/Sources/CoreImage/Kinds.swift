import CoreGraphics
import Foundation

private typealias Input = CIFilter.Input
private let image = Input("inputImage", "CIImage"), background = Input("inputBackgroundImage", "CIImage")
private func number(_ key: String, _ normal: Double, _ slider: ClosedRange<Double>? = nil) -> Input { .init("input" + key, "NSNumber", normal, slider) }
private func point(_ key: String = "Center", _ x: CGFloat = 150, _ y: CGFloat = 150) -> Input { .init("input" + key, "CIVector", CIVector(x: x, y: y)) }
private func vector(_ key: String, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat, _ w: CGFloat) -> Input { .init("input" + key, "CIVector", CIVector(x: x, y: y, z: z, w: w)) }
private func color(_ key: String, _ normal: CIColor) -> Input { .init("input" + key, "CIColor", normal) }

enum Kinds {
    /// Apple does not say what each filter does in numbers. Where its words leave it open, the usual way to do such a thing is taken, so that a picture is as
    /// described but not the same to the last shade. Those that are nothing but a look of Apple's, such as the effects of its camera, are not here.
    static let all: [String: CIFilter.Kind] = {
        typealias Kind = CIFilter.Kind
        var kinds: [String: Kind] = [
            // MARK: Blur
            "CIGaussianBlur": Kind("Gaussian Blur", [kCICategoryBlur], [image, number("Radius", 10, 0...100)]) { $0.inputImage?.gaussian($0[number: "inputRadius"]) },
            "CIBoxBlur": Kind("Box Blur", [kCICategoryBlur], [image, number("Radius", 10, 1...100)]) { $0.inputImage?.box(Int($0[number: "inputRadius"].rounded())) },
            "CIDiscBlur": Kind("Disc Blur", [kCICategoryBlur], [image, number("Radius", 8, 0...100)]) { $0.inputImage?.disc(Int($0[number: "inputRadius"].rounded())) },
            "CIMotionBlur": Kind("Motion Blur", [kCICategoryBlur], [image, number("Radius", 20, 0...100), number("Angle", 0, -Double.pi...Double.pi)]) { $0.inputImage?.motion($0[number: "inputRadius"], $0[number: "inputAngle"]) },
            "CIMedianFilter": Kind("Median", [kCICategoryBlur], [image]) { filter in
                filter.inputImage.map { image in
                    let around = image.clampedToExtent()
                    return CIImage(image.extent) { area in
                        let tile = around.tile(area.wider(1))
                        return Tile(area) { x, y in
                            var near: [Pixel] = []
                            for j in -1...1 { for i in -1...1 { near.append(tile[x + i, y + j]) } }
                            return Pixel(near.map(\.x).sorted()[4], near.map(\.y).sorted()[4], near.map(\.z).sorted()[4], near.map(\.w).sorted()[4])
                        }
                    }
                }
            },
            // MARK: Color
            "CIColorControls": Kind("Color Controls", [kCICategoryColorAdjustment], [image, number("Saturation", 1, 0...2), number("Brightness", 0, -1...1), number("Contrast", 1, 0.25...4)]) { filter in
                let (saturation, brightness, contrast) = (filter.saturation, filter.brightness, filter.contrast)
                return filter.inputImage?.colors { color in
                    let gray = Light.luminance(color)
                    let richer: Pixel = gray + (color - gray) * saturation, offset: Float = (brightness - 0.5) * contrast + 0.5
                    return keeping(color, richer * contrast + offset)
                }
            },
            "CIExposureAdjust": Kind("Exposure Adjust", [kCICategoryColorAdjustment], [image, number("EV", 0, -10...10)]) { filter in
                let times = powf(2, filter.ev)
                return filter.inputImage?.colors { keeping($0, $0 * times) }
            },
            "CIGammaAdjust": Kind("Gamma Adjust", [kCICategoryColorAdjustment], [image, number("Power", 1, 0.25...4)]) { filter in
                let power = filter.power
                return filter.inputImage?.colors { each($0) { powf(max($0, 0), power) } }
            },
            "CIHueAdjust": Kind("Hue Adjust", [kCICategoryColorAdjustment], [image, number("Angle", 0, -Double.pi...Double.pi)]) { filter in
                // Around the line of grays.
                let (c, s) = (cosf(filter.angle), sinf(filter.angle)), same = (1 - c) / 3, side = s / Float(3).squareRoot()
                return filter.inputImage?.colors { color in
                    let (r, g, b) = (color.x, color.y, color.z), sum = (r + g + b) * same
                    return Pixel(sum + r * c + (b - g) * side, sum + g * c + (r - b) * side, sum + b * c + (g - r) * side, color.w)
                }
            },
            "CIVibrance": Kind("Vibrance", [kCICategoryColorAdjustment], [image, number("Amount", 0, -1...1)]) { filter in
                let amount = filter.amount
                return filter.inputImage?.colors { color in
                    // The paler a color, the more it gets.
                    let gray = Light.luminance(color), most = max(color.x, color.y, color.z), least = min(color.x, color.y, color.z), pale = most > 0 ? 1 - (most - least) / most : 1
                    let times: Float = 1 + amount * pale
                    return keeping(color, gray + (color - gray) * times)
                }
            },
            "CIWhitePointAdjust": Kind("White Point Adjust", [kCICategoryColorAdjustment], [image, color("Color", .white)]) { filter in
                let white = filter.color.light
                return filter.inputImage?.colors { keeping($0, $0 * white) }
            },
            "CIColorMatrix": Kind("Color Matrix", [kCICategoryColorAdjustment], [image, vector("RVector", 1, 0, 0, 0), vector("GVector", 0, 1, 0, 0), vector("BVector", 0, 0, 1, 0), vector("AVector", 0, 0, 0, 1), vector("BiasVector", 0, 0, 0, 0)]) { filter in
                let (r, g, b, a, bias) = (filter.rVector.pixel, filter.gVector.pixel, filter.bVector.pixel, filter.aVector.pixel, filter.biasVector.pixel)
                return filter.inputImage?.colors { Pixel(($0 * r).sum(), ($0 * g).sum(), ($0 * b).sum(), ($0 * a).sum()) + bias }
            },
            "CIColorClamp": Kind("Color Clamp", [kCICategoryColorAdjustment], [image, vector("MinComponents", 0, 0, 0, 0), vector("MaxComponents", 1, 1, 1, 1)]) { filter in
                let (low, high) = (filter.minComponents.pixel, filter.maxComponents.pixel)
                return filter.inputImage?.colors { $0.clamped(lowerBound: low, upperBound: pointwiseMax(low, high)) }
            },
            "CIColorPolynomial": Kind("Color Polynomial", [kCICategoryColorAdjustment], [image] + ["Red", "Green", "Blue", "Alpha"].map { vector($0 + "Coefficients", 0, 1, 0, 0) }) { filter in
                let (r, g, b, a) = (filter.redCoefficients.pixel, filter.greenCoefficients.pixel, filter.blueCoefficients.pixel, filter.alphaCoefficients.pixel)
                func value(_ x: Float, _ c: Pixel) -> Float { c.x + x * (c.y + x * (c.z + x * c.w)) }
                return filter.inputImage?.colors { Pixel(value($0.x, r), value($0.y, g), value($0.z, b), value($0.w, a)) }
            },
            "CIColorThreshold": Kind("Color Threshold", [kCICategoryColorAdjustment], [image, number("Threshold", 0.5, 0...1)]) { filter in
                let least = filter.threshold
                return filter.inputImage?.colors { each($0) { $0 >= least ? 1 : 0 } }
            },
            "CILinearToSRGBToneCurve": Kind("Linear to sRGB Tone Curve", [kCICategoryColorAdjustment], [image]) { $0.inputImage?.colors { each($0, Light.encoded) } },
            "CISRGBToneCurveToLinear": Kind("sRGB Tone Curve to Linear", [kCICategoryColorAdjustment], [image]) { $0.inputImage?.colors { each($0, Light.decoded) } },
            "CISepiaTone": Kind("Sepia Tone", [kCICategoryColorEffect], [image, number("Intensity", 1, 0...1)]) { filter in
                let amount = filter.intensity
                return filter.inputImage?.colors { color in
                    let brown = Pixel((color * Pixel(0.393, 0.769, 0.189, 0)).sum(), (color * Pixel(0.349, 0.686, 0.168, 0)).sum(), (color * Pixel(0.272, 0.534, 0.131, 0)).sum(), color.w)
                    return color + (brown - color) * amount
                }
            },
            "CIColorInvert": Kind("Color Invert", [kCICategoryColorEffect], [image]) { $0.inputImage?.colors { keeping($0, 1 - $0) } },
            "CIColorMonochrome": Kind("Color Monochrome", [kCICategoryColorEffect], [image, color("Color", CIColor(red: 0.6, green: 0.45, blue: 0.3)), number("Intensity", 1, 0...1)]) { filter in
                let (one, amount) = (filter.color.light, filter.intensity)
                return filter.inputImage?.colors { keeping($0, $0 + (one * Light.luminance($0) - $0) * amount) }
            },
            "CIColorPosterize": Kind("Color Posterize", [kCICategoryColorEffect], [image, number("Levels", 6, 2...30)]) { filter in
                let steps = max(filter.levels.rounded() - 1, 1)
                return filter.inputImage?.colors { each($0) { Light.decoded((Light.encoded(min(max($0, 0), 1)) * steps).rounded() / steps) } }
            },
            "CIFalseColor": Kind("False Color", [kCICategoryColorEffect], [image, color("Color0", CIColor(red: 0.3, green: 0, blue: 0)), color("Color1", CIColor(red: 1, green: 0.9, blue: 0.8))]) { filter in
                let (dark, light) = (filter.color0.light, filter.color1.light)
                return filter.inputImage?.colors { keeping($0, dark + (light - dark) * Light.luminance($0)) }
            },
            "CIMaskToAlpha": Kind("Mask to Alpha", [kCICategoryColorEffect], [image]) { $0.inputImage?.colors { Pixel(1, 1, 1, Light.luminance($0)) } },
            "CIMaximumComponent": Kind("Maximum Component", [kCICategoryColorEffect], [image]) { $0.inputImage?.colors { let most = max($0.x, $0.y, $0.z); return Pixel(most, most, most, $0.w) } },
            "CIMinimumComponent": Kind("Minimum Component", [kCICategoryColorEffect], [image]) { $0.inputImage?.colors { let least = min($0.x, $0.y, $0.z); return Pixel(least, least, least, $0.w) } },
            "CIVignette": Kind("Vignette", [kCICategoryColorEffect], [image, number("Intensity", 0, -1...1), number("Radius", 1, 0...2)]) { filter in
                guard let image = filter.inputImage, !image.extent.isInfinite else { return filter.inputImage }
                return image.vignette(CGPoint(x: image.extent.midX, y: image.extent.midY), from: 0, to: hypot(Double(image.extent.width), Double(image.extent.height)) / 2 * max(filter[number: "inputRadius"], 0.01), filter.intensity)
            },
            "CIVignetteEffect": Kind("Vignette Effect", [kCICategoryColorEffect], [image, point(), number("Radius", 150, 0...2000), number("Intensity", 1, -1...1), number("Falloff", 0.5, 0...1)]) { filter in
                let radius = filter[number: "inputRadius"]
                return filter.inputImage?.vignette(filter.center, from: radius, to: radius * (1 + max(filter[number: "inputFalloff"], 0.01)), filter.intensity)
            },
            // MARK: Style and sharpness
            "CIPixellate": Kind("Pixellate", [kCICategoryStylize], [image, point(), number("Scale", 8, 1...100)]) { filter in
                guard let image = filter.inputImage else { return nil }
                let size = max(filter[number: "inputScale"], 1), (x, y) = (Double(filter.center.x), Double(filter.center.y)), around = image.clampedToExtent()
                func cells(_ value: Double, _ start: Double) -> Double { ((value - start) / size).rounded(.down) }
                func line(_ cell: Double, _ start: Double) -> Int { Int((start + cell * size).rounded()) }
                return CIImage(image.extent) { area in
                    let first = (x: cells(Double(area.left), x), y: cells(Double(area.bottom), y)), last = (x: cells(Double(area.right), x) + 1, y: cells(Double(area.top), y) + 1)
                    let tile = around.tile(Area(line(first.x, x), line(first.y, y), line(last.x, x), line(last.y, y)))
                    var result = Tile(area)
                    for row in Int(first.y)..<Int(last.y) {
                        for column in Int(first.x)..<Int(last.x) {
                            let cell = Area(line(Double(column), x), line(Double(row), y), line(Double(column + 1), x), line(Double(row + 1), y)), seen = cell.common(area)
                            guard !seen.isEmpty else { continue }
                            var sum = Pixel.zero
                            for j in cell.bottom..<cell.top { for i in cell.left..<cell.right { sum += tile[i, j] } }
                            sum /= Float(cell.width * cell.height)
                            for j in seen.bottom..<seen.top { for i in seen.left..<seen.right { result[i, j] = sum } }
                        }
                    }
                    return result
                }
            },
            "CICrystallize": Kind("Crystallize", [kCICategoryStylize], [image, number("Radius", 20, 1...100), point()]) { filter in
                guard let image = filter.inputImage else { return nil }
                let size = max(filter[number: "inputRadius"], 1) * 1.5, center = filter.center, around = image.clampedToExtent()
                return CIImage(image.extent) { area in
                    let tile = around.tile(area.wider(Int(size * 2) + 2))
                    return Tile(area) { x, y in
                        let cell = CIImage.nearest(Double(x) + 0.5, Double(y) + 0.5, size, center)
                        return tile.between(cell.x, cell.y)
                    }
                }
            },
            "CIPointillize": Kind("Pointillize", [kCICategoryStylize], [image, number("Radius", 20, 1...100), point()]) { filter in
                guard let image = filter.inputImage else { return nil }
                let radius = max(filter[number: "inputRadius"], 1), center = filter.center, around = image.clampedToExtent()
                return CIImage(image.extent) { area in
                    let tile = around.tile(area.wider(Int(radius * 2) + 2))
                    return Tile(area) { x, y in
                        let cell = CIImage.nearest(Double(x) + 0.5, Double(y) + 0.5, radius, center)
                        return tile.between(cell.x, cell.y) * Float(min(max(radius * 0.5 - cell.distance + 0.5, 0), 1))
                    }
                }
            },
            "CIEdges": Kind("Edges", [kCICategoryStylize], [image, number("Intensity", 1, 0...10)]) { filter in
                guard let image = filter.inputImage else { return nil }
                let amount = filter.intensity, around = image.clampedToExtent()
                return CIImage(image.extent) { area in
                    let tile = around.tile(area.wider(1))
                    return Tile(area) { x, y in
                        let one = tile[x + 1, y + 1] - tile[x, y], other = tile[x + 1, y] - tile[x, y + 1]
                        var edge = (one * one + other * other).squareRoot() * amount
                        edge.w = tile[x, y].w
                        return edge.clamped(lowerBound: .zero, upperBound: Pixel(repeating: 1))
                    }
                }
            },
            "CIUnsharpMask": Kind("Unsharp Mask", [kCICategorySharpen], [image, number("Radius", 2.5, 0...100), number("Intensity", 0.5, 0...1)]) { filter in
                guard let image = filter.inputImage else { return nil }
                let amount = filter.intensity
                return image.with(image.clampedToExtent().gaussian(filter[number: "inputRadius"]), image.extent) { keeping($0, pointwiseMax($0 + ($0 - $1) * amount, .zero)) }
            },
            "CISharpenLuminance": Kind("Sharpen Luminance", [kCICategorySharpen], [image, number("Sharpness", 0.4, 0...2), number("Radius", 1.69, 0...20)]) { filter in
                guard let image = filter.inputImage else { return nil }
                let amount = filter.sharpness
                return image.with(image.clampedToExtent().gaussian(filter[number: "inputRadius"]), image.extent) { keeping($0, pointwiseMax($0 + Light.luminance($0 - $1) * amount, .zero)) }
            },
            // MARK: Places
            "CILanczosScaleTransform": Kind("Lanczos Scale Transform", [kCICategoryGeometryAdjustment], [image, number("Scale", 1, 0.05...1.5), number("AspectRatio", 1, 0.5...2)]) { $0.inputImage?.lanczos($0[number: "inputScale"] * $0[number: "inputAspectRatio"], $0[number: "inputScale"]) },
            "CIAffineTransform": Kind("Affine Transform", [kCICategoryGeometryAdjustment], [image, Input("inputTransform", "NSValue", CGAffineTransform.identity)]) { $0.inputImage?.transformed(by: $0["inputTransform"] ?? .identity) },
            "CIAffineClamp": Kind("Affine Clamp", [kCICategoryGeometryAdjustment], [image, Input("inputTransform", "NSValue", CGAffineTransform.identity)]) { $0.inputImage?.transformed(by: $0["inputTransform"] ?? .identity).clampedToExtent() },
            "CICrop": Kind("Crop", [kCICategoryGeometryAdjustment], [image, vector("Rectangle", 0, 0, 300, 300)]) { $0.inputImage?.cropped(to: $0[rect: "inputRectangle"]) },
            // MARK: Out of nothing
            "CIConstantColorGenerator": Kind("Constant Color", [kCICategoryGenerator], [color("Color", .red)]) { CIImage(color: $0.color) },
            "CIQRCodeGenerator": Kind("QR Code Generator", [kCICategoryGenerator], [Input("inputMessage", "NSData"), Input("inputCorrectionLevel", "NSString", "M")]) { filter in
                let message: Data? = filter["inputMessage"]
                return message.flatMap { QRCode([UInt8]($0), QRCode.Correction(rawValue: filter.correctionLevel) ?? .medium) }.map { .modules($0.rows, quiet: 1) }
            },
            "CICode128BarcodeGenerator": Kind("Code 128 Barcode Generator", [kCICategoryGenerator], [Input("inputMessage", "NSData"), number("QuietSpace", 7, 0...20), number("BarcodeHeight", 32, 1...500)]) { filter in
                let message: Data? = filter["inputMessage"]
                guard let bars = message.flatMap({ Code128.bars([UInt8]($0)) }) else { return nil }
                let quiet = Int(filter.quietSpace.rounded()), high = max(1, Int(filter.barcodeHeight.rounded()))
                return CIImage(CGRect(x: 0, y: 0, width: bars.count + 2 * quiet, height: high + 2 * quiet)) { area in
                    Tile(area) { x, y in bars.indices.contains(x - quiet) && bars[x - quiet] && y >= quiet && y < quiet + high ? Pixel(0, 0, 0, 1) : Pixel(1, 1, 1, 1) }
                }
            },
            "CICheckerboardGenerator": Kind("Checkerboard", [kCICategoryGenerator], [point(), color("Color0", .white), color("Color1", .black), number("Width", 80, 0...800), number("Sharpness", 1, 0...1)]) { filter in
                pattern(filter) { x, y in (x + y) & 1 }
            },
            "CIStripesGenerator": Kind("Stripes", [kCICategoryGenerator], [point(), color("Color0", .white), color("Color1", .black), number("Width", 80, 0...800), number("Sharpness", 1, 0...1)]) { filter in
                pattern(filter) { x, _ in x & 1 }
            },
            "CIRandomGenerator": Kind("Random Generator", [kCICategoryGenerator], []) { _ in
                CIImage(.infinite) { area in
                    Tile(area) { x, y in
                        let (a, b) = CIImage.scattered(x, y), (c, d) = CIImage.scattered(x ^ 0x5555_5555, y)
                        return Pixel(Float(a), Float(b), Float(c), 1) * Float(d)
                    }
                }
            },
            "CILinearGradient": Kind("Linear Gradient", [kCICategoryGradient], [point("Point0", 0, 0), point("Point1", 200, 200), color("Color0", .white), color("Color1", .black)]) { line($0) { $0 } },
            "CISmoothLinearGradient": Kind("Smooth Linear Gradient", [kCICategoryGradient], [point("Point0", 0, 0), point("Point1", 200, 200), color("Color0", .white), color("Color1", .black)]) { line($0) { $0 * $0 * (3 - 2 * $0) } },
            "CIRadialGradient": Kind("Radial Gradient", [kCICategoryGradient], [point(), number("Radius0", 5, 0...800), number("Radius1", 100, 0...800), color("Color0", .white), color("Color1", .black)]) { filter in
                let (x, y, inner, outer) = (Float(filter.center.x), Float(filter.center.y), filter.radius0, filter.radius1)
                return gradient(filter) { i, j in
                    let distance = ((i - x) * (i - x) + (j - y) * (j - y)).squareRoot()
                    return inner == outer ? (distance < inner ? 0 : 1) : (distance - inner) / (outer - inner)
                }
            },
            // MARK: Two pictures
            "CIDissolveTransition": Kind("Dissolve", [kCICategoryTransition], [image, Input("inputTargetImage", "CIImage"), number("Time", 0, 0...1)]) { filter in
                guard let image = filter.inputImage, let target = filter.targetImage else { return filter.inputImage }
                let time = min(max(filter.time, 0), 1)
                return image.with(target, image.extent.union(target.extent)) { $0 + ($1 - $0) * time }
            },
        ]
        for (name, title, part) in [("CIAreaAverage", "Area Average", { (tile: Tile) in tile.pixels.reduce(.zero, +) / Float(tile.pixels.count) }),
                                    ("CIAreaMaximum", "Area Maximum", { $0.pixels.reduce(Pixel.zero) { pointwiseMax($0, $1) } }),
                                    ("CIAreaMinimum", "Area Minimum", { $0.pixels.reduce(Pixel(repeating: 1)) { pointwiseMin($0, $1) } })] as [(String, String, (Tile) -> Pixel)] {
            kinds[name] = Kind(title, [kCICategoryReduction], [image, vector("Extent", 0, 0, 640, 80)]) { filter in
                filter.inputImage.map { image in
                    let whole = Area(filter[rect: "inputExtent"].intersection(image.extent))
                    return CIImage(CGRect(x: 0, y: 0, width: 1, height: 1)) { area in
                        let color = whole.isEmpty ? .zero : part(image.tile(whole))
                        return Tile(area) { _, _ in color }
                    }
                }
            }
        }
        for (name, title, share) in [("CIBlendWithMask", "Blend with Mask", { Light.luminance($0) }), ("CIBlendWithAlphaMask", "Blend with Alpha Mask", { $0.w }),
                                     ("CIBlendWithRedMask", "Blend with Red Mask", { $0.x }), ("CIBlendWithBlueMask", "Blend with Blue Mask", { $0.z })] as [(String, String, (Pixel) -> Float)] {
            kinds[name] = Kind(title, [kCICategoryStylize], [image, background, Input("inputMaskImage", "CIImage")]) { filter in
                guard let image = filter.inputImage else { return nil }
                let back = filter.backgroundImage ?? .empty()
                guard let mask = filter.maskImage else { return back }
                let shown = image.with(mask, image.extent) { $0 * min(max(share($1), 0), 1) }
                return shown.with(back.with(mask, back.extent) { $0 * (1 - min(max(share($1), 0), 1)) }, image.extent.union(back.extent)) { $0 + $1 }
            }
        }
        /// As the drawing of what has opacity goes: of `a` over `b`, with the colors times the opacity.
        let composites: [(String, String, (Pixel, Pixel) -> Pixel)] = [
            ("CISourceOverCompositing", "Source Over", { a, b in a + b * (1 - a.w) }), ("CISourceAtopCompositing", "Source Atop", { a, b in a * b.w + b * (1 - a.w) }),
            ("CISourceInCompositing", "Source In", { a, b in a * b.w }), ("CISourceOutCompositing", "Source Out", { a, b in a * (1 - b.w) }),
            ("CIAdditionCompositing", "Addition", { a, b in var sum = a + b; sum.w = min(sum.w, 1); return sum }), ("CIMultiplyCompositing", "Multiply", { a, b in a * b }),
            ("CIMaximumCompositing", "Maximum", { a, b in pointwiseMax(a, b) }), ("CIMinimumCompositing", "Minimum", { a, b in pointwiseMin(a, b) }),
        ]
        /// What becomes of one part of a color over that of another; what is not covered stays.
        let blends: [(String, String, (Float, Float) -> Float)] = [
            ("CIMultiplyBlendMode", "Multiply Blend Mode", { $0 * $1 }), ("CIScreenBlendMode", "Screen Blend Mode", { $0 + $1 - $0 * $1 }), ("CIOverlayBlendMode", "Overlay Blend Mode", { hard($1, $0) }),
            ("CIDarkenBlendMode", "Darken Blend Mode", { min($0, $1) }), ("CILightenBlendMode", "Lighten Blend Mode", { max($0, $1) }), ("CIDifferenceBlendMode", "Difference Blend Mode", { abs($0 - $1) }),
            ("CIExclusionBlendMode", "Exclusion Blend Mode", { $0 + $1 - 2 * $0 * $1 }), ("CIHardLightBlendMode", "Hard Light Blend Mode", { hard($0, $1) }),
            ("CISoftLightBlendMode", "Soft Light Blend Mode", { a, b in a <= 0.5 ? b - (1 - 2 * a) * b * (1 - b) : b + (2 * a - 1) * ((b <= 0.25 ? ((16 * b - 12) * b + 4) * b : b.squareRoot()) - b) }),
            ("CIColorDodgeBlendMode", "Color Dodge Blend Mode", { a, b in b <= 0 ? 0 : a >= 1 ? 1 : min(1, b / (1 - a)) }), ("CIColorBurnBlendMode", "Color Burn Blend Mode", { a, b in b >= 1 ? 1 : a <= 0 ? 0 : 1 - min(1, (1 - b) / a) }),
        ]
        for (name, title, blend) in composites + blends.map({ name, title, part in (name, title, { a, b in
            let (p, q) = (a.w > 0 ? a / a.w : a, b.w > 0 ? b / b.w : b), mixed = Pixel(part(p.x, q.x), part(p.y, q.y), part(p.z, q.z), 1)
            return a * (1 - b.w) + b * (1 - a.w) + mixed * (a.w * b.w)
        }) }) {
            kinds[name] = Kind(title, [kCICategoryCompositeOperation], [image, background]) { filter in
                guard let image = filter.inputImage else { return filter.backgroundImage }
                guard let back = filter.backgroundImage else { return image }
                return image.with(back, image.extent.union(back.extent), blend)
            }
        }
        return kinds
    }()
}

private func hard(_ a: Float, _ b: Float) -> Float { a <= 0.5 ? 2 * a * b : 1 - 2 * (1 - a) * (1 - b) }
/// A new color with the opacity of the old one.
private func keeping(_ color: Pixel, _ new: Pixel) -> Pixel { Pixel(new.x, new.y, new.z, color.w) }
private func each(_ color: Pixel, _ change: (Float) -> Float) -> Pixel { Pixel(change(color.x), change(color.y), change(color.z), color.w) }

private func pattern(_ filter: CIFilter, _ which: @escaping (Int, Int) -> Int) -> CIImage {
    let (x, y, width) = (Double(filter.center.x), Double(filter.center.y), max(filter[number: "inputWidth"], 1)), colors = [filter.color0.light, filter.color1.light]
    return CIImage(.infinite) { area in Tile(area) { colors[which(Int(((Double($0) + 0.5 - x) / width).rounded(.down)), Int(((Double($1) + 0.5 - y) / width).rounded(.down)))] } }
}
private func gradient(_ filter: CIFilter, _ place: @escaping (Float, Float) -> Float) -> CIImage {
    let (from, to) = (filter.color0.light, filter.color1.light)
    return CIImage(.infinite) { area in Tile(area) { from + (to - from) * min(max(place(Float($0) + 0.5, Float($1) + 0.5), 0), 1) } }
}
private func line(_ filter: CIFilter, _ curve: @escaping (Float) -> Float) -> CIImage {
    let (x, y) = (Float(filter.point0.x), Float(filter.point0.y)), (u, v) = (Float(filter.point1.x) - x, Float(filter.point1.y) - y), length = max(u * u + v * v, 1e-6)
    return gradient(filter) { curve(min(max((($0 - x) * u + ($1 - y) * v) / length, 0), 1)) }
}
extension CIImage {
    /// Darker from one distance to another.
    fileprivate func vignette(_ center: CGPoint, from: Double, to: Double, _ amount: Float) -> CIImage {
        let (x, y) = (Double(center.x), Double(center.y))
        return CIImage(extent) { area in
            var tile = self.tile(area)
            for j in area.bottom..<area.top {
                for i in area.left..<area.right {
                    let part = min(max((hypot(Double(i) + 0.5 - x, Double(j) + 0.5 - y) - from) / max(to - from, 1e-6), 0), 1), color = tile[i, j]
                    tile[i, j] = keeping(color, color * max(0, 1 - amount * Float(part * part)))
                }
            }
            return tile
        }
    }
    /// A code of squares, the topmost row first, each a pixel, and white around it.
    fileprivate static func modules(_ rows: [[Bool]], quiet: Int) -> CIImage {
        let size = rows.count + 2 * quiet
        return CIImage(CGRect(x: 0, y: 0, width: size, height: size)) { area in
            Tile(area) { x, y in
                let (column, row) = (x - quiet, size - 1 - y - quiet)
                return rows.indices.contains(row) && rows.indices.contains(column) && rows[row][column] ? Pixel(0, 0, 0, 1) : Pixel(1, 1, 1, 1)
            }
        }
    }
}
