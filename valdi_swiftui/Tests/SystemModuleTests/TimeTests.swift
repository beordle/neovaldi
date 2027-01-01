import CoreMedia
import Foundation
import Testing

private func t(_ value: Int64, _ scale: Int32) -> CMTime { CMTime(value: value, timescale: scale) }

@Suite struct TimeTests {
    @Test func aSumHasTheScaleOfBoth() {
        let sum = t(1, 2) + t(1, 3)
        #expect(sum.value == 5 && sum.timescale == 6 && !sum.hasBeenRounded)
        let same = t(5, 600) - t(7, 600)
        #expect(same.value == -2 && same.timescale == 600)
        // 90000 and 44100 have one of 4410000... and two large ones have none.
        #expect((t(1, 90000) + t(1, 44100)).timescale == 4_410_000)
        let large = t(1, 2_147_483_647) + t(1, 2_147_483_629)
        #expect(large.timescale == kCMTimeMaxTimescale && large.hasBeenRounded && large.value == 2)
        // A sum that is too long gets a coarser scale.
        let long = t(.max, 4) + t(.max, 4)
        #expect(long.timescale == 2 && long.isNumeric && abs(long.seconds - Double(Int64.max) / 2) < 1e4)
        #expect((t(.max, 1) + t(.max, 1)).isPositiveInfinity)
    }
    @Test func whatIsNoNumberGoesOn() {
        #expect((CMTime.positiveInfinity + t(1, 1)).isPositiveInfinity && !(CMTime.positiveInfinity + .negativeInfinity).isValid && !(CMTime.positiveInfinity - .positiveInfinity).isValid)
        #expect((t(1, 1) - .positiveInfinity).isNegativeInfinity && (CMTime.indefinite + t(1, 1)).isIndefinite && !(CMTime.invalid + t(1, 1)).isValid)
        #expect(CMTime.positiveInfinity.seconds == .infinity && CMTime.indefinite.seconds.isNaN && CMTime.invalid.seconds.isNaN && !CMTime().isValid)
        #expect(!CMTime(value: 1, timescale: 0).isValid)
        #expect(CMTimeMultiply(.positiveInfinity, multiplier: -2).isNegativeInfinity)
    }
    @Test func theyHaveAnOrder() {
        let order = [CMTime.negativeInfinity, t(-1, 2), .zero, t(1, 3), t(1, 2), .indefinite, .positiveInfinity, .invalid]
        #expect(order.shuffled().sorted() == order)
        #expect(t(1, 2) == t(300, 600) && t(1, 2).hashValue == t(300, 600).hashValue && Set([t(0, 1), t(0, 600)]).count == 1 && CMTimeCompare(t(1, 2), t(2, 3)) == -1)
        // A later round of a loop is later.
        #expect(CMTimeMakeWithEpoch(value: 0, timescale: 1, epoch: 1) > t(100, 1))
    }
    @Test func secondsAreTheClosestThatThereIs() {
        #expect(CMTime(seconds: 1.5, preferredTimescale: 600) == t(900, 600) && !CMTime(seconds: 1.5, preferredTimescale: 600).hasBeenRounded)
        let third = CMTime(seconds: 1 / 3, preferredTimescale: 100)
        #expect(third.value == 33 && third.hasBeenRounded)
        #expect(CMTime(seconds: 1e12, preferredTimescale: 1_000_000_000).isNumeric && CMTime(seconds: .infinity, preferredTimescale: 1).isPositiveInfinity && !CMTime(seconds: 1, preferredTimescale: 0).isValid)
    }
    @Test func anotherScaleIsRoundedAsAskedFor() {
        let time = t(-25, 10)
        let made: [CMTimeRoundingMethod: Int64] = [.roundHalfAwayFromZero: -3, .roundTowardZero: -2, .roundAwayFromZero: -3, .roundTowardPositiveInfinity: -2, .roundTowardNegativeInfinity: -3]
        for (method, value) in made { #expect(CMTimeConvertScale(time, timescale: 1, method: method).value == value, "\(method)") }
        #expect(time.convertScale(1000, method: .default).value == -2500 && !time.convertScale(1000, method: .default).hasBeenRounded)
    }
    @Test func parts() {
        #expect(CMTimeMultiplyByRatio(t(1, 1), multiplier: 1, divisor: 3) == t(1, 3) && CMTimeMultiplyByRatio(t(600, 600), multiplier: 1, divisor: 2).timescale == 600)
        let float = CMTimeMultiplyByFloat64(t(1, 600), multiplier: 0.5)
        #expect(float.timescale == 76800 && float == t(1, 1200) && CMTimeAbsoluteValue(t(-3, 2)) == t(3, 2))
    }
    @Test func ranges() {
        let range = CMTimeRange(start: t(1, 1), duration: t(4, 1))
        #expect(range.end == t(5, 1) && range.containsTime(t(1, 1)) && !range.containsTime(t(5, 1)) && range.containsTimeRange(CMTimeRange(start: t(2, 1), end: t(5, 1))))
        #expect(range.intersection(CMTimeRange(start: t(3, 1), duration: t(9, 1))) == CMTimeRange(start: t(3, 1), end: t(5, 1)) && range.intersection(CMTimeRange(start: t(7, 1), duration: t(1, 1))).isEmpty)
        #expect(range.union(CMTimeRange(start: t(7, 1), duration: t(1, 1))) == CMTimeRange(start: t(1, 1), end: t(8, 1)))
        #expect(!CMTimeRange(start: t(0, 1), duration: t(-1, 1)).isValid && !CMTimeRange.invalid.isValid && CMTimeRange.zero.isEmpty)
        #expect(CMTimeClampToRange(t(9, 1), range: range) == t(5, 1))
    }
    @Test func inAListOfObjects() {
        let value = NSValue(time: t(3, 2))
        #expect(value.timeValue == t(3, 2) && value == NSValue(time: t(6, 4)) && value != NSValue(time: t(1, 1)) && !value.timeRangeValue.isValid)
        #expect(NSValue(timeRange: CMTimeRange(start: .zero, duration: t(1, 1))).timeRangeValue.duration == t(1, 1))
    }
}
