#if !canImport(Darwin)
import _FoundationICU
import Foundation

/// What a measurement is of, which says the units that a region measures it in.
public struct MeasurementFormatUnitUsage<UnitType: Dimension>: Codable, Hashable, Sendable {
    /// As the library for languages calls it; nil for the unit that is given.
    let name: String?
    public static var general: MeasurementFormatUnitUsage { .init(name: "default") }
    public static var asProvided: MeasurementFormatUnitUsage { .init(name: nil) }
}
extension MeasurementFormatUnitUsage where UnitType == UnitLength {
    public static var person: MeasurementFormatUnitUsage { .init(name: "person") }
    public static var personHeight: MeasurementFormatUnitUsage { .init(name: "person-height") }
    public static var road: MeasurementFormatUnitUsage { .init(name: "road") }
    public static var focalLength: MeasurementFormatUnitUsage { .init(name: "focal-length") }
    public static var rainfall: MeasurementFormatUnitUsage { .init(name: "rainfall") }
    public static var snowfall: MeasurementFormatUnitUsage { .init(name: "snowfall") }
    public static var visibility: MeasurementFormatUnitUsage { .init(name: "visiblty") }
}
extension MeasurementFormatUnitUsage where UnitType == UnitMass { public static var personWeight: MeasurementFormatUnitUsage { .init(name: "person") } }
extension MeasurementFormatUnitUsage where UnitType == UnitTemperature {
    public static var person: MeasurementFormatUnitUsage { .init(name: "person") }
    public static var weather: MeasurementFormatUnitUsage { .init(name: "weather") }
}
extension MeasurementFormatUnitUsage where UnitType == UnitVolume { public static var liquid: MeasurementFormatUnitUsage { .init(name: "fluid") } }
extension MeasurementFormatUnitUsage where UnitType == UnitSpeed { public static var wind: MeasurementFormatUnitUsage { .init(name: "wind") } }
extension MeasurementFormatUnitUsage where UnitType == UnitPressure { public static var barometric: MeasurementFormatUnitUsage { .init(name: "baromtrc") } }
extension MeasurementFormatUnitUsage where UnitType == UnitEnergy {
    public static var food: MeasurementFormatUnitUsage { .init(name: "food") }
    public static var workout: MeasurementFormatUnitUsage { .init(name: "food") }
}

extension Measurement where UnitType: Dimension {
    /// Writes a measurement with its unit in a language, in the units that its region uses for this.
    public struct FormatStyle: Foundation.FormatStyle, Sendable {
        public struct UnitWidth: Codable, Hashable, Sendable {
            let name: String
            public static var wide: UnitWidth { UnitWidth(name: "full-name") }
            public static var abbreviated: UnitWidth { UnitWidth(name: "short") }
            public static var narrow: UnitWidth { UnitWidth(name: "narrow") }
        }
        public var width: UnitWidth
        public var hidesScaleName: Bool
        public var locale: Locale
        public var usage: MeasurementFormatUnitUsage<UnitType>?
        public var numberFormatStyle: FloatingPointFormatStyle<Double>?

        public init(width: UnitWidth, locale: Locale = .autoupdatingCurrent, usage: MeasurementFormatUnitUsage<UnitType> = .general, numberFormatStyle: FloatingPointFormatStyle<Double>? = nil) {
            self.init(width, locale, usage, false, numberFormatStyle)
        }
        fileprivate init(_ width: UnitWidth, _ locale: Locale, _ usage: MeasurementFormatUnitUsage<UnitType>, _ hidesScaleName: Bool, _ numberFormatStyle: FloatingPointFormatStyle<Double>?) {
            (self.width, self.locale, self.usage, self.hidesScaleName, self.numberFormatStyle) = (width, locale, usage, hidesScaleName, numberFormatStyle)
        }
        public func locale(_ locale: Locale) -> FormatStyle {
            var style = self
            style.locale = locale
            return style
        }
        public func format(_ measurement: Measurement<UnitType>) -> String {
            let locale = locale.known
            guard let unit = UnitNames.of(measurement.unit) else {
                // One of the app's own, of which only its sign is known.
                return "\((numberFormatStyle ?? .number).locale(locale).format(measurement.value))\u{A0}\(measurement.unit.symbol)"
            }
            func written(_ unit: String, _ usage: String?, exactly: Bool = false) -> MeasurementFormatter.Written? {
                let skeleton = ["unit/\(unit)", "unit-width-\(width.name)", usage.map { "usage/\($0)" }, exactly ? ".##########" : nil].compactMap { $0 }.joined(separator: " ")
                return MeasurementFormatter.written(measurement.value, skeleton, locale.identifier)
            }
            let hidesScale = hidesScaleName && measurement.unit is UnitTemperature
            // Which unit a region wants, and how much that is, is told together; the scale can only be left out of a known one.
            guard var result = written(unit, usage?.name, exactly: hidesScale || numberFormatStyle != nil) else { return "\(measurement.value) \(measurement.unit.symbol)" }
            let value = result.value
            if hidesScale, let short = MeasurementFormatter.written(numberFormatStyle == nil ? value.rounded() : value, "unit/generic unit-width-\(width.name)", locale.identifier) { result = short }
            guard let numberFormatStyle else { return result.text }
            return result.text.replacingCharacters(in: result.number, with: numberFormatStyle.locale(locale).format(value))
        }
    }
    public func formatted() -> String { FormatStyle(width: .abbreviated).format(self) }
}
extension Measurement.FormatStyle where UnitType == UnitTemperature {
    /// Without the name of the scale, as weather is told: 21°.
    public init(width: UnitWidth = .abbreviated, locale: Locale = .autoupdatingCurrent, usage: MeasurementFormatUnitUsage<UnitType> = .general, hidesScaleName: Bool = false, numberFormatStyle: FloatingPointFormatStyle<Double>? = nil) {
        self.init(width, locale, usage, hidesScaleName, numberFormatStyle)
    }
}
extension Measurement {
    public func formatted<S: Foundation.FormatStyle>(_ style: S) -> S.FormatOutput where S.FormatInput == Measurement<UnitType> { style.format(self) }
}
extension FormatStyle {
    public static func measurement<UnitType: Dimension>(width: Measurement<UnitType>.FormatStyle.UnitWidth, usage: MeasurementFormatUnitUsage<UnitType> = .general, numberFormatStyle: FloatingPointFormatStyle<Double>? = nil) -> Self
        where Self == Measurement<UnitType>.FormatStyle { Self(width, .autoupdatingCurrent, usage, false, numberFormatStyle) }
    public static func measurement(width: Measurement<UnitTemperature>.FormatStyle.UnitWidth = .abbreviated, usage: MeasurementFormatUnitUsage<UnitTemperature> = .general, hidesScaleName: Bool = false, numberFormatStyle: FloatingPointFormatStyle<Double>? = nil) -> Self
        where Self == Measurement<UnitTemperature>.FormatStyle { Self(width, .autoupdatingCurrent, usage, hidesScaleName, numberFormatStyle) }
}

/// Writes numbers with their units by the library for languages that Foundation itself uses.
private enum MeasurementFormatter {
    struct Written {
        let text: String
        /// Where the number stands in it, and how much it is, in the unit that was chosen.
        let number: Range<String.Index>, value: Double
    }
    /// Making one takes far longer than using it. They are kept for as long as the program runs.
    private struct Formatter: @unchecked Sendable { let pointer: OpaquePointer }
    private nonisolated(unsafe) static var formatters: [String: Formatter] = [:]
    private static let lock = NSLock()

    static func written(_ value: Double, _ skeleton: String, _ locale: String) -> Written? {
        var status = U_ZERO_ERROR
        lock.lock()
        defer { lock.unlock() }
        let name = locale + " " + skeleton
        if formatters[name] == nil {
            let units = Array(skeleton.utf16)
            guard let made = swift_unumf_openForSkeletonAndLocale(units, Int32(units.count), locale, &status), status.rawValue <= 0 else { return nil }
            formatters[name] = Formatter(pointer: made)
        }
        guard let formatter = formatters[name]?.pointer, let result = swift_unumf_openResult(&status) else { return nil }
        defer { swift_unumf_closeResult(result) }
        swift_unumf_formatDouble(formatter, value, result, &status)
        var text = [UInt16](repeating: 0, count: 256), digits = [CChar](repeating: 0, count: 64)
        let count = swift_unumf_resultToString(result, &text, Int32(text.count), &status)
        _ = swift_unumf_resultToDecimalNumber(result, &digits, Int32(digits.count), &status)
        guard status.rawValue <= 0, let positions = swift_ufieldpositer_open(&status) else { return nil }
        defer { swift_ufieldpositer_close(positions) }
        swift_unumf_resultGetAllFieldPositions(result, positions, &status)
        let parts = [UNUM_INTEGER_FIELD, UNUM_FRACTION_FIELD, UNUM_DECIMAL_SEPARATOR_FIELD, UNUM_GROUPING_SEPARATOR_FIELD, UNUM_SIGN_FIELD].map { Int32($0.rawValue) }
        var begin: Int32 = 0, end: Int32 = 0, from = count, to: Int32 = 0
        while case let field = swift_ufieldpositer_next(positions, &begin, &end), field >= 0 {
            if parts.contains(field) { (from, to) = (min(from, begin), max(to, end)) }
        }
        let string = String(decoding: text[..<Int(count)], as: UTF16.self)
        guard from < to, let value = Double(String(cString: digits)) else { return nil }
        return Written(text: string, number: String.Index(utf16Offset: Int(from), in: string)..<String.Index(utf16Offset: Int(to), in: string), value: value)
    }
}

/// What the library calls the units of Foundation.
private enum UnitNames {
    static func of(_ unit: Dimension) -> String? {
        let units: [(Dimension, String)] = switch unit {
        case is UnitLength: length
        case is UnitArea: area
        case is UnitVolume: volume
        case is UnitMass: mass
        case is UnitTemperature: [(UnitTemperature.celsius, "celsius"), (UnitTemperature.fahrenheit, "fahrenheit"), (UnitTemperature.kelvin, "kelvin")]
        case is UnitSpeed: [(UnitSpeed.metersPerSecond, "meter-per-second"), (UnitSpeed.kilometersPerHour, "kilometer-per-hour"), (UnitSpeed.milesPerHour, "mile-per-hour"), (UnitSpeed.knots, "knot")]
        case is UnitDuration:
            [(UnitDuration.hours, "hour"), (UnitDuration.minutes, "minute"), (UnitDuration.seconds, "second"), (UnitDuration.milliseconds, "millisecond"), (UnitDuration.microseconds, "microsecond"),
             (UnitDuration.nanoseconds, "nanosecond")]
        case is UnitAngle: [(UnitAngle.degrees, "degree"), (UnitAngle.arcMinutes, "arc-minute"), (UnitAngle.arcSeconds, "arc-second"), (UnitAngle.radians, "radian"), (UnitAngle.revolutions, "revolution")]
        case is UnitEnergy: [(UnitEnergy.kilojoules, "kilojoule"), (UnitEnergy.joules, "joule"), (UnitEnergy.kilocalories, "kilocalorie"), (UnitEnergy.calories, "calorie"), (UnitEnergy.kilowattHours, "kilowatt-hour")]
        case is UnitPower:
            [(UnitPower.gigawatts, "gigawatt"), (UnitPower.megawatts, "megawatt"), (UnitPower.kilowatts, "kilowatt"), (UnitPower.watts, "watt"), (UnitPower.milliwatts, "milliwatt"), (UnitPower.horsepower, "horsepower")]
        case is UnitPressure:
            [(UnitPressure.newtonsPerMetersSquared, "pascal"), (UnitPressure.megapascals, "megapascal"), (UnitPressure.kilopascals, "kilopascal"), (UnitPressure.hectopascals, "hectopascal"),
             (UnitPressure.inchesOfMercury, "inch-ofhg"), (UnitPressure.bars, "bar"), (UnitPressure.millibars, "millibar"), (UnitPressure.millimetersOfMercury, "millimeter-ofhg"),
             (UnitPressure.poundsForcePerSquareInch, "pound-force-per-square-inch")]
        case is UnitFrequency: [(UnitFrequency.gigahertz, "gigahertz"), (UnitFrequency.megahertz, "megahertz"), (UnitFrequency.kilohertz, "kilohertz"), (UnitFrequency.hertz, "hertz")]
        case is UnitElectricCurrent: [(UnitElectricCurrent.amperes, "ampere"), (UnitElectricCurrent.milliamperes, "milliampere")]
        case is UnitElectricPotentialDifference: [(UnitElectricPotentialDifference.volts, "volt")]
        case is UnitElectricResistance: [(UnitElectricResistance.ohms, "ohm")]
        case is UnitIlluminance: [(UnitIlluminance.lux, "lux")]
        case is UnitFuelEfficiency:
            [(UnitFuelEfficiency.litersPer100Kilometers, "liter-per-100-kilometer"), (UnitFuelEfficiency.milesPerGallon, "mile-per-gallon"), (UnitFuelEfficiency.milesPerImperialGallon, "mile-per-gallon-imperial")]
        case is UnitAcceleration: [(UnitAcceleration.metersPerSecondSquared, "meter-per-square-second"), (UnitAcceleration.gravity, "g-force")]
        case is UnitInformationStorage:
            [(UnitInformationStorage.bits, "bit"), (UnitInformationStorage.kilobits, "kilobit"), (UnitInformationStorage.megabits, "megabit"), (UnitInformationStorage.gigabits, "gigabit"),
             (UnitInformationStorage.bytes, "byte"), (UnitInformationStorage.kilobytes, "kilobyte"), (UnitInformationStorage.megabytes, "megabyte"), (UnitInformationStorage.gigabytes, "gigabyte"),
             (UnitInformationStorage.terabytes, "terabyte"), (UnitInformationStorage.petabytes, "petabyte")]
        default: []
        }
        return units.first { $0.0 == unit }?.1
    }
    private static var length: [(Dimension, String)] {
        [(UnitLength.kilometers, "kilometer"), (UnitLength.meters, "meter"), (UnitLength.decimeters, "decimeter"), (UnitLength.centimeters, "centimeter"), (UnitLength.millimeters, "millimeter"),
         (UnitLength.micrometers, "micrometer"), (UnitLength.nanometers, "nanometer"), (UnitLength.picometers, "picometer"), (UnitLength.inches, "inch"), (UnitLength.feet, "foot"), (UnitLength.yards, "yard"),
         (UnitLength.miles, "mile"), (UnitLength.scandinavianMiles, "mile-scandinavian"), (UnitLength.lightyears, "light-year"), (UnitLength.nauticalMiles, "nautical-mile"), (UnitLength.fathoms, "fathom"),
         (UnitLength.furlongs, "furlong"), (UnitLength.astronomicalUnits, "astronomical-unit"), (UnitLength.parsecs, "parsec")]
    }
    private static var area: [(Dimension, String)] {
        [(UnitArea.squareKilometers, "square-kilometer"), (UnitArea.squareMeters, "square-meter"), (UnitArea.squareCentimeters, "square-centimeter"), (UnitArea.squareInches, "square-inch"),
         (UnitArea.squareFeet, "square-foot"), (UnitArea.squareYards, "square-yard"), (UnitArea.squareMiles, "square-mile"), (UnitArea.acres, "acre"), (UnitArea.hectares, "hectare")]
    }
    private static var volume: [(Dimension, String)] {
        [(UnitVolume.megaliters, "megaliter"), (UnitVolume.liters, "liter"), (UnitVolume.deciliters, "deciliter"), (UnitVolume.centiliters, "centiliter"), (UnitVolume.milliliters, "milliliter"),
         (UnitVolume.cubicKilometers, "cubic-kilometer"), (UnitVolume.cubicMeters, "cubic-meter"), (UnitVolume.cubicCentimeters, "cubic-centimeter"), (UnitVolume.cubicInches, "cubic-inch"),
         (UnitVolume.cubicFeet, "cubic-foot"), (UnitVolume.cubicYards, "cubic-yard"), (UnitVolume.cubicMiles, "cubic-mile"), (UnitVolume.acreFeet, "acre-foot"), (UnitVolume.bushels, "bushel"),
         (UnitVolume.teaspoons, "teaspoon"), (UnitVolume.tablespoons, "tablespoon"), (UnitVolume.fluidOunces, "fluid-ounce"), (UnitVolume.cups, "cup"), (UnitVolume.pints, "pint"), (UnitVolume.quarts, "quart"),
         (UnitVolume.gallons, "gallon"), (UnitVolume.imperialFluidOunces, "fluid-ounce-imperial"), (UnitVolume.imperialGallons, "gallon-imperial"), (UnitVolume.metricCups, "cup-metric")]
    }
    private static var mass: [(Dimension, String)] {
        [(UnitMass.kilograms, "kilogram"), (UnitMass.grams, "gram"), (UnitMass.milligrams, "milligram"), (UnitMass.micrograms, "microgram"), (UnitMass.ounces, "ounce"), (UnitMass.pounds, "pound"),
         (UnitMass.stones, "stone"), (UnitMass.metricTons, "tonne"), (UnitMass.shortTons, "ton"), (UnitMass.carats, "carat"), (UnitMass.ouncesTroy, "ounce-troy")]
    }
}
#endif
