import CoreGraphics
import Foundation

// The filters as Apple declares them in `CoreImage.CIFilterBuiltins`: each has the values of its keys as properties.

public protocol CIGaussianBlur: CIFilterProtocol { var inputImage: CIImage? { get set }; var radius: Float { get set } }
public protocol CIBoxBlur: CIFilterProtocol { var inputImage: CIImage? { get set }; var radius: Float { get set } }
public protocol CIDiscBlur: CIFilterProtocol { var inputImage: CIImage? { get set }; var radius: Float { get set } }
public protocol CIMotionBlur: CIFilterProtocol { var inputImage: CIImage? { get set }; var radius: Float { get set }; var angle: Float { get set } }
public protocol CIMedian: CIFilterProtocol { var inputImage: CIImage? { get set } }
public protocol CIColorControls: CIFilterProtocol { var inputImage: CIImage? { get set }; var saturation: Float { get set }; var brightness: Float { get set }; var contrast: Float { get set } }
public protocol CIExposureAdjust: CIFilterProtocol { var inputImage: CIImage? { get set }; var ev: Float { get set } }
public protocol CIGammaAdjust: CIFilterProtocol { var inputImage: CIImage? { get set }; var power: Float { get set } }
public protocol CIHueAdjust: CIFilterProtocol { var inputImage: CIImage? { get set }; var angle: Float { get set } }
public protocol CIVibrance: CIFilterProtocol { var inputImage: CIImage? { get set }; var amount: Float { get set } }
public protocol CIWhitePointAdjust: CIFilterProtocol { var inputImage: CIImage? { get set }; var color: CIColor { get set } }
public protocol CIColorMatrix: CIFilterProtocol { var inputImage: CIImage? { get set }; var rVector: CIVector { get set }; var gVector: CIVector { get set }; var bVector: CIVector { get set }; var aVector: CIVector { get set }; var biasVector: CIVector { get set } }
public protocol CIColorClamp: CIFilterProtocol { var inputImage: CIImage? { get set }; var minComponents: CIVector { get set }; var maxComponents: CIVector { get set } }
public protocol CIColorPolynomial: CIFilterProtocol { var inputImage: CIImage? { get set }; var redCoefficients: CIVector { get set }; var greenCoefficients: CIVector { get set }; var blueCoefficients: CIVector { get set }; var alphaCoefficients: CIVector { get set } }
public protocol CIColorThreshold: CIFilterProtocol { var inputImage: CIImage? { get set }; var threshold: Float { get set } }
public protocol CILinearToSRGBToneCurve: CIFilterProtocol { var inputImage: CIImage? { get set } }
public protocol CISRGBToneCurveToLinear: CIFilterProtocol { var inputImage: CIImage? { get set } }
public protocol CISepiaTone: CIFilterProtocol { var inputImage: CIImage? { get set }; var intensity: Float { get set } }
public protocol CIColorInvert: CIFilterProtocol { var inputImage: CIImage? { get set } }
public protocol CIColorMonochrome: CIFilterProtocol { var inputImage: CIImage? { get set }; var color: CIColor { get set }; var intensity: Float { get set } }
public protocol CIColorPosterize: CIFilterProtocol { var inputImage: CIImage? { get set }; var levels: Float { get set } }
public protocol CIFalseColor: CIFilterProtocol { var inputImage: CIImage? { get set }; var color0: CIColor { get set }; var color1: CIColor { get set } }
public protocol CIMaskToAlpha: CIFilterProtocol { var inputImage: CIImage? { get set } }
public protocol CIMaximumComponent: CIFilterProtocol { var inputImage: CIImage? { get set } }
public protocol CIMinimumComponent: CIFilterProtocol { var inputImage: CIImage? { get set } }
public protocol CIVignette: CIFilterProtocol { var inputImage: CIImage? { get set }; var intensity: Float { get set }; var radius: Float { get set } }
public protocol CIVignetteEffect: CIFilterProtocol { var inputImage: CIImage? { get set }; var center: CGPoint { get set }; var radius: Float { get set }; var intensity: Float { get set }; var falloff: Float { get set } }
public protocol CIPixellate: CIFilterProtocol { var inputImage: CIImage? { get set }; var center: CGPoint { get set }; var scale: Float { get set } }
public protocol CICrystallize: CIFilterProtocol { var inputImage: CIImage? { get set }; var radius: Float { get set }; var center: CGPoint { get set } }
public protocol CIPointillize: CIFilterProtocol { var inputImage: CIImage? { get set }; var radius: Float { get set }; var center: CGPoint { get set } }
public protocol CIEdges: CIFilterProtocol { var inputImage: CIImage? { get set }; var intensity: Float { get set } }
public protocol CIBlendWithMask: CIFilterProtocol { var inputImage: CIImage? { get set }; var backgroundImage: CIImage? { get set }; var maskImage: CIImage? { get set } }
public protocol CISharpenLuminance: CIFilterProtocol { var inputImage: CIImage? { get set }; var sharpness: Float { get set }; var radius: Float { get set } }
public protocol CIUnsharpMask: CIFilterProtocol { var inputImage: CIImage? { get set }; var radius: Float { get set }; var intensity: Float { get set } }
public protocol CILanczosScaleTransform: CIFilterProtocol { var inputImage: CIImage? { get set }; var scale: Float { get set }; var aspectRatio: Float { get set } }
public protocol CIQRCodeGenerator: CIFilterProtocol { var message: Data { get set }; var correctionLevel: String { get set } }
public protocol CICode128BarcodeGenerator: CIFilterProtocol { var message: Data { get set }; var quietSpace: Float { get set }; var barcodeHeight: Float { get set } }
public protocol CICheckerboardGenerator: CIFilterProtocol { var center: CGPoint { get set }; var color0: CIColor { get set }; var color1: CIColor { get set }; var width: Float { get set }; var sharpness: Float { get set } }
public protocol CIStripesGenerator: CIFilterProtocol { var center: CGPoint { get set }; var color0: CIColor { get set }; var color1: CIColor { get set }; var width: Float { get set }; var sharpness: Float { get set } }
public protocol CIRandomGenerator: CIFilterProtocol {}
public protocol CILinearGradient: CIFilterProtocol { var point0: CGPoint { get set }; var point1: CGPoint { get set }; var color0: CIColor { get set }; var color1: CIColor { get set } }
public protocol CISmoothLinearGradient: CIFilterProtocol { var point0: CGPoint { get set }; var point1: CGPoint { get set }; var color0: CIColor { get set }; var color1: CIColor { get set } }
public protocol CIRadialGradient: CIFilterProtocol { var center: CGPoint { get set }; var radius0: Float { get set }; var radius1: Float { get set }; var color0: CIColor { get set }; var color1: CIColor { get set } }
public protocol CICompositeOperation: CIFilterProtocol { var inputImage: CIImage? { get set }; var backgroundImage: CIImage? { get set } }
public protocol CIAreaReductionFilter: CIFilterProtocol { var inputImage: CIImage? { get set }; var extent: CGRect { get set } }
public protocol CIDissolveTransition: CIFilterProtocol { var inputImage: CIImage? { get set }; var targetImage: CIImage? { get set }; var time: Float { get set } }

private final class GaussianBlur: CIFilter, CIGaussianBlur {}
private final class BoxBlur: CIFilter, CIBoxBlur {}
private final class DiscBlur: CIFilter, CIDiscBlur {}
private final class MotionBlur: CIFilter, CIMotionBlur {}
private final class Median: CIFilter, CIMedian {}
private final class ColorControls: CIFilter, CIColorControls {}
private final class ExposureAdjust: CIFilter, CIExposureAdjust {}
private final class GammaAdjust: CIFilter, CIGammaAdjust {}
private final class HueAdjust: CIFilter, CIHueAdjust {}
private final class Vibrance: CIFilter, CIVibrance {}
private final class WhitePointAdjust: CIFilter, CIWhitePointAdjust {}
private final class ColorMatrix: CIFilter, CIColorMatrix {}
private final class ColorClamp: CIFilter, CIColorClamp {}
private final class ColorPolynomial: CIFilter, CIColorPolynomial {}
private final class ColorThreshold: CIFilter, CIColorThreshold {}
private final class LinearToSRGBToneCurve: CIFilter, CILinearToSRGBToneCurve {}
private final class SRGBToneCurveToLinear: CIFilter, CISRGBToneCurveToLinear {}
private final class SepiaTone: CIFilter, CISepiaTone {}
private final class ColorInvert: CIFilter, CIColorInvert {}
private final class ColorMonochrome: CIFilter, CIColorMonochrome {}
private final class ColorPosterize: CIFilter, CIColorPosterize {}
private final class FalseColor: CIFilter, CIFalseColor {}
private final class MaskToAlpha: CIFilter, CIMaskToAlpha {}
private final class MaximumComponent: CIFilter, CIMaximumComponent {}
private final class MinimumComponent: CIFilter, CIMinimumComponent {}
private final class Vignette: CIFilter, CIVignette {}
private final class VignetteEffect: CIFilter, CIVignetteEffect {}
private final class Pixellate: CIFilter, CIPixellate {}
private final class Crystallize: CIFilter, CICrystallize {}
private final class Pointillize: CIFilter, CIPointillize {}
private final class Edges: CIFilter, CIEdges {}
private final class BlendWithMask: CIFilter, CIBlendWithMask {}
private final class SharpenLuminance: CIFilter, CISharpenLuminance {}
private final class UnsharpMask: CIFilter, CIUnsharpMask {}
private final class LanczosScaleTransform: CIFilter, CILanczosScaleTransform {}
private final class QRCodeGenerator: CIFilter, CIQRCodeGenerator {}
private final class Code128BarcodeGenerator: CIFilter, CICode128BarcodeGenerator {}
private final class CheckerboardGenerator: CIFilter, CICheckerboardGenerator {}
private final class StripesGenerator: CIFilter, CIStripesGenerator {}
private final class RandomGenerator: CIFilter, CIRandomGenerator {}
private final class LinearGradient: CIFilter, CILinearGradient {}
private final class SmoothLinearGradient: CIFilter, CISmoothLinearGradient {}
private final class RadialGradient: CIFilter, CIRadialGradient {}
private final class CompositeOperation: CIFilter, CICompositeOperation {}
private final class AreaReductionFilter: CIFilter, CIAreaReductionFilter {}
private final class DissolveTransition: CIFilter, CIDissolveTransition {}

extension CIFilter {
    public class func gaussianBlur() -> any CIFilter & CIGaussianBlur { make(GaussianBlur.self, "CIGaussianBlur") }
    public class func boxBlur() -> any CIFilter & CIBoxBlur { make(BoxBlur.self, "CIBoxBlur") }
    public class func discBlur() -> any CIFilter & CIDiscBlur { make(DiscBlur.self, "CIDiscBlur") }
    public class func motionBlur() -> any CIFilter & CIMotionBlur { make(MotionBlur.self, "CIMotionBlur") }
    public class func median() -> any CIFilter & CIMedian { make(Median.self, "CIMedianFilter") }
    public class func colorControls() -> any CIFilter & CIColorControls { make(ColorControls.self, "CIColorControls") }
    public class func exposureAdjust() -> any CIFilter & CIExposureAdjust { make(ExposureAdjust.self, "CIExposureAdjust") }
    public class func gammaAdjust() -> any CIFilter & CIGammaAdjust { make(GammaAdjust.self, "CIGammaAdjust") }
    public class func hueAdjust() -> any CIFilter & CIHueAdjust { make(HueAdjust.self, "CIHueAdjust") }
    public class func vibrance() -> any CIFilter & CIVibrance { make(Vibrance.self, "CIVibrance") }
    public class func whitePointAdjust() -> any CIFilter & CIWhitePointAdjust { make(WhitePointAdjust.self, "CIWhitePointAdjust") }
    public class func colorMatrix() -> any CIFilter & CIColorMatrix { make(ColorMatrix.self, "CIColorMatrix") }
    public class func colorClamp() -> any CIFilter & CIColorClamp { make(ColorClamp.self, "CIColorClamp") }
    public class func colorPolynomial() -> any CIFilter & CIColorPolynomial { make(ColorPolynomial.self, "CIColorPolynomial") }
    public class func colorThreshold() -> any CIFilter & CIColorThreshold { make(ColorThreshold.self, "CIColorThreshold") }
    public class func linearToSRGBToneCurve() -> any CIFilter & CILinearToSRGBToneCurve { make(LinearToSRGBToneCurve.self, "CILinearToSRGBToneCurve") }
    public class func sRGBToneCurveToLinear() -> any CIFilter & CISRGBToneCurveToLinear { make(SRGBToneCurveToLinear.self, "CISRGBToneCurveToLinear") }
    public class func sepiaTone() -> any CIFilter & CISepiaTone { make(SepiaTone.self, "CISepiaTone") }
    public class func colorInvert() -> any CIFilter & CIColorInvert { make(ColorInvert.self, "CIColorInvert") }
    public class func colorMonochrome() -> any CIFilter & CIColorMonochrome { make(ColorMonochrome.self, "CIColorMonochrome") }
    public class func colorPosterize() -> any CIFilter & CIColorPosterize { make(ColorPosterize.self, "CIColorPosterize") }
    public class func falseColor() -> any CIFilter & CIFalseColor { make(FalseColor.self, "CIFalseColor") }
    public class func maskToAlpha() -> any CIFilter & CIMaskToAlpha { make(MaskToAlpha.self, "CIMaskToAlpha") }
    public class func maximumComponent() -> any CIFilter & CIMaximumComponent { make(MaximumComponent.self, "CIMaximumComponent") }
    public class func minimumComponent() -> any CIFilter & CIMinimumComponent { make(MinimumComponent.self, "CIMinimumComponent") }
    public class func vignette() -> any CIFilter & CIVignette { make(Vignette.self, "CIVignette") }
    public class func vignetteEffect() -> any CIFilter & CIVignetteEffect { make(VignetteEffect.self, "CIVignetteEffect") }
    public class func pixellate() -> any CIFilter & CIPixellate { make(Pixellate.self, "CIPixellate") }
    public class func crystallize() -> any CIFilter & CICrystallize { make(Crystallize.self, "CICrystallize") }
    public class func pointillize() -> any CIFilter & CIPointillize { make(Pointillize.self, "CIPointillize") }
    public class func edges() -> any CIFilter & CIEdges { make(Edges.self, "CIEdges") }
    public class func blendWithMask() -> any CIFilter & CIBlendWithMask { make(BlendWithMask.self, "CIBlendWithMask") }
    public class func blendWithAlphaMask() -> any CIFilter & CIBlendWithMask { make(BlendWithMask.self, "CIBlendWithAlphaMask") }
    public class func blendWithRedMask() -> any CIFilter & CIBlendWithMask { make(BlendWithMask.self, "CIBlendWithRedMask") }
    public class func blendWithBlueMask() -> any CIFilter & CIBlendWithMask { make(BlendWithMask.self, "CIBlendWithBlueMask") }
    public class func sharpenLuminance() -> any CIFilter & CISharpenLuminance { make(SharpenLuminance.self, "CISharpenLuminance") }
    public class func unsharpMask() -> any CIFilter & CIUnsharpMask { make(UnsharpMask.self, "CIUnsharpMask") }
    public class func lanczosScaleTransform() -> any CIFilter & CILanczosScaleTransform { make(LanczosScaleTransform.self, "CILanczosScaleTransform") }
    public class func qrCodeGenerator() -> any CIFilter & CIQRCodeGenerator { make(QRCodeGenerator.self, "CIQRCodeGenerator") }
    public class func code128BarcodeGenerator() -> any CIFilter & CICode128BarcodeGenerator { make(Code128BarcodeGenerator.self, "CICode128BarcodeGenerator") }
    public class func checkerboardGenerator() -> any CIFilter & CICheckerboardGenerator { make(CheckerboardGenerator.self, "CICheckerboardGenerator") }
    public class func stripesGenerator() -> any CIFilter & CIStripesGenerator { make(StripesGenerator.self, "CIStripesGenerator") }
    public class func randomGenerator() -> any CIFilter & CIRandomGenerator { make(RandomGenerator.self, "CIRandomGenerator") }
    public class func linearGradient() -> any CIFilter & CILinearGradient { make(LinearGradient.self, "CILinearGradient") }
    public class func smoothLinearGradient() -> any CIFilter & CISmoothLinearGradient { make(SmoothLinearGradient.self, "CISmoothLinearGradient") }
    public class func radialGradient() -> any CIFilter & CIRadialGradient { make(RadialGradient.self, "CIRadialGradient") }
    public class func sourceOverCompositing() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CISourceOverCompositing") }
    public class func sourceAtopCompositing() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CISourceAtopCompositing") }
    public class func sourceInCompositing() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CISourceInCompositing") }
    public class func sourceOutCompositing() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CISourceOutCompositing") }
    public class func additionCompositing() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIAdditionCompositing") }
    public class func multiplyCompositing() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIMultiplyCompositing") }
    public class func maximumCompositing() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIMaximumCompositing") }
    public class func minimumCompositing() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIMinimumCompositing") }
    public class func multiplyBlendMode() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIMultiplyBlendMode") }
    public class func screenBlendMode() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIScreenBlendMode") }
    public class func overlayBlendMode() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIOverlayBlendMode") }
    public class func darkenBlendMode() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIDarkenBlendMode") }
    public class func lightenBlendMode() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CILightenBlendMode") }
    public class func differenceBlendMode() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIDifferenceBlendMode") }
    public class func exclusionBlendMode() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIExclusionBlendMode") }
    public class func hardLightBlendMode() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIHardLightBlendMode") }
    public class func softLightBlendMode() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CISoftLightBlendMode") }
    public class func colorDodgeBlendMode() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIColorDodgeBlendMode") }
    public class func colorBurnBlendMode() -> any CIFilter & CICompositeOperation { make(CompositeOperation.self, "CIColorBurnBlendMode") }
    public class func areaAverage() -> any CIFilter & CIAreaReductionFilter { make(AreaReductionFilter.self, "CIAreaAverage") }
    public class func areaMaximum() -> any CIFilter & CIAreaReductionFilter { make(AreaReductionFilter.self, "CIAreaMaximum") }
    public class func areaMinimum() -> any CIFilter & CIAreaReductionFilter { make(AreaReductionFilter.self, "CIAreaMinimum") }
    public class func dissolveTransition() -> any CIFilter & CIDissolveTransition { make(DissolveTransition.self, "CIDissolveTransition") }

    // Each key is the name of the property with `input` before it.
    var inputImage: CIImage? { get { self["inputImage"] } set { self["inputImage"] = newValue } }
    var radius: Float { get { self[float: "inputRadius"] } set { self[float: "inputRadius"] = newValue } }
    var angle: Float { get { self[float: "inputAngle"] } set { self[float: "inputAngle"] = newValue } }
    var saturation: Float { get { self[float: "inputSaturation"] } set { self[float: "inputSaturation"] = newValue } }
    var brightness: Float { get { self[float: "inputBrightness"] } set { self[float: "inputBrightness"] = newValue } }
    var contrast: Float { get { self[float: "inputContrast"] } set { self[float: "inputContrast"] = newValue } }
    var ev: Float { get { self[float: "inputEV"] } set { self[float: "inputEV"] = newValue } }
    var power: Float { get { self[float: "inputPower"] } set { self[float: "inputPower"] = newValue } }
    var amount: Float { get { self[float: "inputAmount"] } set { self[float: "inputAmount"] = newValue } }
    var color: CIColor { get { self[color: "inputColor"] } set { self[color: "inputColor"] = newValue } }
    var rVector: CIVector { get { self[vector: "inputRVector"] } set { self[vector: "inputRVector"] = newValue } }
    var gVector: CIVector { get { self[vector: "inputGVector"] } set { self[vector: "inputGVector"] = newValue } }
    var bVector: CIVector { get { self[vector: "inputBVector"] } set { self[vector: "inputBVector"] = newValue } }
    var aVector: CIVector { get { self[vector: "inputAVector"] } set { self[vector: "inputAVector"] = newValue } }
    var biasVector: CIVector { get { self[vector: "inputBiasVector"] } set { self[vector: "inputBiasVector"] = newValue } }
    var minComponents: CIVector { get { self[vector: "inputMinComponents"] } set { self[vector: "inputMinComponents"] = newValue } }
    var maxComponents: CIVector { get { self[vector: "inputMaxComponents"] } set { self[vector: "inputMaxComponents"] = newValue } }
    var redCoefficients: CIVector { get { self[vector: "inputRedCoefficients"] } set { self[vector: "inputRedCoefficients"] = newValue } }
    var greenCoefficients: CIVector { get { self[vector: "inputGreenCoefficients"] } set { self[vector: "inputGreenCoefficients"] = newValue } }
    var blueCoefficients: CIVector { get { self[vector: "inputBlueCoefficients"] } set { self[vector: "inputBlueCoefficients"] = newValue } }
    var alphaCoefficients: CIVector { get { self[vector: "inputAlphaCoefficients"] } set { self[vector: "inputAlphaCoefficients"] = newValue } }
    var threshold: Float { get { self[float: "inputThreshold"] } set { self[float: "inputThreshold"] = newValue } }
    var intensity: Float { get { self[float: "inputIntensity"] } set { self[float: "inputIntensity"] = newValue } }
    var levels: Float { get { self[float: "inputLevels"] } set { self[float: "inputLevels"] = newValue } }
    var color0: CIColor { get { self[color: "inputColor0"] } set { self[color: "inputColor0"] = newValue } }
    var color1: CIColor { get { self[color: "inputColor1"] } set { self[color: "inputColor1"] = newValue } }
    var center: CGPoint { get { self[point: "inputCenter"] } set { self[point: "inputCenter"] = newValue } }
    var falloff: Float { get { self[float: "inputFalloff"] } set { self[float: "inputFalloff"] = newValue } }
    var scale: Float { get { self[float: "inputScale"] } set { self[float: "inputScale"] = newValue } }
    var backgroundImage: CIImage? { get { self["inputBackgroundImage"] } set { self["inputBackgroundImage"] = newValue } }
    var maskImage: CIImage? { get { self["inputMaskImage"] } set { self["inputMaskImage"] = newValue } }
    var sharpness: Float { get { self[float: "inputSharpness"] } set { self[float: "inputSharpness"] = newValue } }
    var aspectRatio: Float { get { self[float: "inputAspectRatio"] } set { self[float: "inputAspectRatio"] = newValue } }
    var message: Data { get { self["inputMessage"] ?? Data() } set { self["inputMessage"] = newValue } }
    var correctionLevel: String { get { self["inputCorrectionLevel"] ?? "M" } set { self["inputCorrectionLevel"] = newValue } }
    var quietSpace: Float { get { self[float: "inputQuietSpace"] } set { self[float: "inputQuietSpace"] = newValue } }
    var barcodeHeight: Float { get { self[float: "inputBarcodeHeight"] } set { self[float: "inputBarcodeHeight"] = newValue } }
    var width: Float { get { self[float: "inputWidth"] } set { self[float: "inputWidth"] = newValue } }
    var point0: CGPoint { get { self[point: "inputPoint0"] } set { self[point: "inputPoint0"] = newValue } }
    var point1: CGPoint { get { self[point: "inputPoint1"] } set { self[point: "inputPoint1"] = newValue } }
    var radius0: Float { get { self[float: "inputRadius0"] } set { self[float: "inputRadius0"] = newValue } }
    var radius1: Float { get { self[float: "inputRadius1"] } set { self[float: "inputRadius1"] = newValue } }
    var extent: CGRect { get { self[rect: "inputExtent"] } set { self[rect: "inputExtent"] = newValue } }
    var targetImage: CIImage? { get { self["inputTargetImage"] } set { self["inputTargetImage"] = newValue } }
    var time: Float { get { self[float: "inputTime"] } set { self[float: "inputTime"] = newValue } }
}
