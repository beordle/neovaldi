import FoundationAdditions
import XCTest

/// The progress of a web page, where Foundation has none.
final class ProgressTests: XCTestCase {
    func testWhoObservesHearsOfEachStep() {
        let progress = _Progress(totalUnitCount: 4)
        nonisolated(unsafe) var heard: [Double] = []
        let observation = progress.observe(\.fractionCompleted, options: [.new]) { _, change in heard.append(change.newValue!) }
        progress.completedUnitCount = 1
        progress.completedUnitCount = 1
        progress.completedUnitCount = 4
        XCTAssertEqual(heard, [0.25, 1])
        XCTAssertTrue(progress.isFinished)
        observation.invalidate()
        progress.completedUnitCount = 2
        XCTAssertEqual(heard.count, 2)
    }

    func testItIsCancelledOnce() {
        let progress = _Progress(totalUnitCount: 1)
        nonisolated(unsafe) var count = 0, heard = 0
        let observation = progress.observe(\.isCancelled) { _, _ in heard += 1 }
        progress.cancellationHandler = { count += 1 }
        progress.cancel()
        progress.cancel()
        XCTAssertTrue(progress.isCancelled)
        XCTAssertEqual([count, heard], [1, 1])
        observation.invalidate()
    }
}
